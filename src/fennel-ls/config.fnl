"Config
This module is in charge of setting up the default settings.

Settings are stored in `server.configuration`.
config.reload should be the only function that ever writes
to server.configuration. Every other use case should be read-only."

;; TODO: Settings to set the warning levels of lints
;; Setting to allow all globals

(local files (require :fennel-ls.files))
(local docs (require :fennel-ls.docs))
(local index (require :fennel-ls.index))
(local macro-imports (require :fennel-ls.macro-imports))
(local utils (require :fennel-ls.utils))
(local lint (require :fennel-ls.lint))
(local message (require :fennel-ls.message))
(local {: view &as fennel} (require :fennel))
(local {: path->uri : uri->path} (require :fennel-ls.uri))

(local option-mt {})
(fn option [default-value ?validate]
  "A flsproject.fnl configuration option. The user can provide any value that matches the type of default-value"
  (setmetatable {: default-value :validate ?validate} option-mt))

;; this default configuration gets merged with the user-provided ones
;; the (option) values can be overridden by the user, instead of doing the merge logic
(local default-configuration
  {:fennel-path (option "./?.fnl;./?/init.fnl;src/?.fnl;src/?/init.fnl")
   :macro-path (option (table.concat ["./?.fnlm" "./?/init.fnlm"
                                      "./?.fnl" "./?/init-macros.fnl"
                                      "./?/init.fnl"
                                      "src/?.fnlm" "src/?/init.fnlm"
                                      "src/?.fnl" "src/?/init-macros.fnl"
                                      "src/?/init.fnl"] ";"))
   :lua-version (option "lua54" docs.validate-lua-version)
   :lints (collect [_ lint (ipairs lint.list)]
            lint.name (option (not lint.disabled)))
   :libraries (option {} docs.validate-libraries)
   :compiler-instruction-limit (option -1)
   :search-step-limit (option 1000)
   :plugins (option [])
   :extra-globals (option "")
   :fnlfmt (option false)
   :fnlfmt-command (option "fnlfmt")
   :auto-import (option true)})

(fn extend-path [?root extra]
  (if (not= (type extra) :string) ?root
      ?root (.. ?root "." extra)
      extra))

(fn copy [t] (collect [k v (pairs t)] k v))

(fn select-keys [t ...]
  (collect [_ k (ipairs [...])] k (. t k)))

(fn safe-require [module-name]
  (let [modules {:fennel-ls.message (require :fennel-ls.message)
                 :fennel-ls.analyzer (require :fennel-ls.analyzer)
                 :fennel (select-keys (require :fennel)
                                      :sym? :list? :table? :varg? :sequence? :sym-char?
                                      :gensym :ast-source :multi-sym? :view :sym :list)}]
    (assert (. modules module-name) (.. "module not found: " module-name))))

(fn safe-env []
  (let [g {:table (copy table) :math (copy math) :string (copy string)
           : pairs : ipairs : select : tostring : tonumber :bit (rawget _G :bit)
           : pcall : xpcall : next : print : type : assert : error : _VERSION
           :utf8 (-?> (rawget _G :utf8) (copy)) :require safe-require}]
    (set g._G g)
    g))

(fn load-plugins [?plugins]
  (when ?plugins
    (each [_ plugin-path (ipairs ?plugins)]
      (let [plugin (fennel.dofile plugin-path {:env (safe-env)})]
        (each [name l (pairs (or plugin.lints []))]
          (lint.add-lint name l))))
    ;; potential lints may have changed; recalculate which are allowed
    (set default-configuration.lints
         (collect [_ lint (ipairs lint.list)]
           lint.name (option (not lint.disabled))))))

(fn apply-default-configuration [default ?flsproject ?parent ?name invalid]
  (if (= (getmetatable default) option-mt)
      (let [setting (case-try ?flsproject
                      nil (?. ?parent :all)
                      nil default.default-value)]
        (if (not= (type setting) (type default.default-value))
            (do (invalid (.. (or ?name "flsproject.fnl") " must be a " (type default.default-value)) ?flsproject ?parent)
                default.default-value)
            default.validate
            (case-try (default.validate setting #(invalid $ ?flsproject ?parent))
                      nil default.default-value)
            setting))
      (= :table (type default))
      (case (type ?flsproject)
        (where (or :table :nil))
        (do
          (when (= (type ?flsproject) :table)
            (each [k (pairs ?flsproject)]
              (when (not (. default k))
                (invalid (.. "didn't expect " (or (extend-path ?name k) "flsproject.fnl") "\n"
                             "valid keys: " (view (doto (icollect [k (pairs default)] k)
                                                        table.sort)))
                         (. ?flsproject k)
                         ?flsproject))))
          (collect [k (pairs default)]
              k (apply-default-configuration
                  (. default k)
                  (?. ?flsproject k)
                  ?flsproject
                  (extend-path ?name k)
                  invalid)))
        _ (do (invalid (.. "expected " (or ?name "flsproject.fnl") " to be a table") ?flsproject ?parent)
              (apply-default-configuration default nil ?parent ?name invalid)))
      (error (.. "This is a bug with fennel-ls: default-configuration has a key that isn't a table or option: " ?name))))

(λ make-configuration [?flsproject invalid]
  (load-plugins (?. ?flsproject :plugins))
  (apply-default-configuration default-configuration ?flsproject nil nil invalid))

(λ choose-position-encoding [init-params]
  "fennel-ls natively uses utf-8, so the goal is to choose positionEncoding=\"utf-8\".
However, when not an option, fennel-ls will fall back to positionEncoding=\"utf-16\" (with a performance hit)."
  (let [?position-encodings (?. init-params :capabilities :general :positionEncodings)
        utf8?
        (if (= (type ?position-encodings) :table)
          (accumulate [utf-8? false
                       _ encoding (ipairs ?position-encodings)
                       &until utf-8?]
            (or (= encoding :utf-8)
                (= encoding :utf8)))
          false)]
    (if utf8?
      :utf-8
      :utf-16)))

(local config-file-names [".flsproject.fnl" "flsproject.fnl"])

(fn candidate-path [server name]
  (-?> server.root-uri
       uri->path
       (utils.path-join name)
       path->uri))

(fn file-exists? [server uri]
  (if (?. server.preload uri)
      true
      (let [file (io.open (uri->path uri) "r")]
        (when file
          (file:close)
          true))))

(fn flsproject-path [server]
  "The explicit --config path, or the first project config file that exists.
   `.flsproject.fnl` is preferred over the legacy `flsproject.fnl`."
  (if server.config-path
      (candidate-path server server.config-path)
      (accumulate [found nil _ name (ipairs config-file-names) &until found]
        (let [uri (candidate-path server name)]
          (when (and uri (file-exists? server uri))
            uri)))))

(λ reload [server ?config]
  ;; clear out macros from fennel
  (each [k (pairs fennel.macro-loaded)] (tset fennel.macro-loaded k nil))
  (docs.set-workspace! server)
  (set server.configuration
       (make-configuration
        (or ?config
            (case-try (flsproject-path server)
              path (files.read-file server path)
              {: text : uri} (case [(pcall (fennel.parser text uri))]
                               [true _ result] result)
              (catch _ nil)))
      ;; according to the spec it is valid to send showMessage during initialization
      ;; but eglot will only flash the message briefly before replacing it with
      ;; another message, and probably other clients will do similarly. so queue
      ;; up the warnings to send *after* the initialization is complete. cheesy, eh?
      #(table.insert server.queue (message.show-message $1 :WARN))))
  (docs.reload server)
  (index.invalidate! server)
  (set server.module-list nil)
  (set server.module-list-key nil)
  (macro-imports.invalidate! server))

(λ initialize [server params]
  (set server.queue [])
  (set server.files {})
  (set server.files-pending-lint {})
  (set server.modules {})
  (set server.macro-modules {})
  (set server.root-uri params.rootUri)
  (set server.client-capabilities params.capabilities)
  (set server.next-request-id 1)
  (index.initialize server)
  (set server.position-encoding (choose-position-encoding params))
  (set server.client-capable-of-good-completions?
       ;; if client supports CompletionClientCapabilites.completionList.itemDefaults.editRange
       ;;                and CompletionClientCapabilites.completionList.itemDefaults.data
       (case (?. params :capabilities :textDocument :completion :completionList :itemDefaults)
          completion-item-defaults  (and (accumulate [found nil _ v (ipairs completion-item-defaults) &until found] (= v :editRange))
                                         (accumulate [found nil _ v (ipairs completion-item-defaults) &until found] (= v :data)))))
  (set server.client-capable-of-insert-replace-completions? (?. params :capabilities :textDocument :completion :completionItem :insertReplaceSupport))
  (set server.client-capable-of-snippets? (?. params :capabilities :textDocument :completion :completionItem :snippetSupport))
  (set server.client-capable-of-pull-diagnostics? (or (?. params :capabilities :textDocument :diagnostic)
                                                      (not (?. params :capabilities :textDocument :publishDiagnostics))))
  (reload server))

{: initialize
 : reload
 : make-configuration
 : flsproject-path}
