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
(local json (require :dkjson))
(local {: path->uri : uri->path} (require :fennel-ls.uri))

(local config-file-name ".flsproject.json")
(local legacy-config-file-names [".flsproject.fnl" "flsproject.fnl"])

(local option-mt {})
(fn option [default-value ?validate]
  "A .flsproject.json configuration option. The user can provide any value that matches the type of default-value"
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
   :package-path (option package.path)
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

(fn extend-path-vector [?path key]
  (let [path (or ?path [])
        result []]
    (each [_ part (ipairs path)]
      (table.insert result part))
    (table.insert result key)
    result))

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
  (when (and (= :table (type ?plugins))
             (not= ?plugins json.null))
    (each [_ plugin-path (ipairs ?plugins)]
      (when (= :string (type plugin-path))
        (let [plugin (fennel.dofile plugin-path {:env (safe-env)})]
          (each [name l (pairs (or plugin.lints []))]
            (lint.add-lint name l))))))
  ;; potential lints may have changed; recalculate which are allowed
  (set default-configuration.lints
       (collect [_ lint (ipairs lint.list)]
         lint.name (option (not lint.disabled)))))

(fn apply-default-configuration [default ?flsproject ?parent ?name invalid ?path]
  (if (= ?flsproject json.null)
      (do
        (invalid (.. (or ?name config-file-name) " cannot be null")
                 ?flsproject ?parent ?path)
        (if (= (getmetatable default) option-mt)
            default.default-value
            (= :table (type default))
            (apply-default-configuration default nil ?parent ?name invalid ?path)
            (error (.. "This is a bug with fennel-ls: default-configuration has a key that isn't a table or option: " ?name))))
      (= (getmetatable default) option-mt)
      (let [setting (case-try ?flsproject
                      nil (?. ?parent :all)
                      nil default.default-value)]
        (if (not= (type setting) (type default.default-value))
            (do (invalid (.. (or ?name config-file-name) " must be a " (type default.default-value))
                         ?flsproject ?parent ?path)
                default.default-value)
            default.validate
            (case-try (default.validate setting #(invalid $ ?flsproject ?parent ?path))
                      nil default.default-value)
            setting))
      (= :table (type default))
      (case (type ?flsproject)
        (where (or :table :nil))
        (do
          (when (= (type ?flsproject) :table)
            (each [k (pairs ?flsproject)]
              (when (not (. default k))
                (invalid (.. "didn't expect " (or (extend-path ?name k) config-file-name) "\n"
                             "valid keys: " (view (doto (icollect [k (pairs default)] k)
                                                        table.sort)))
                         (. ?flsproject k)
                         ?flsproject
                         (extend-path-vector ?path k)))))
          (collect [k (pairs default)]
              k (apply-default-configuration
                  (. default k)
                  (?. ?flsproject k)
                  ?flsproject
                  (extend-path ?name k)
                  invalid
                  (extend-path-vector ?path k))))
        _ (do (invalid (.. "expected " (or ?name config-file-name) " to be a table")
                       ?flsproject ?parent ?path)
              (apply-default-configuration default nil ?parent ?name invalid ?path)))
      (error (.. "This is a bug with fennel-ls: default-configuration has a key that isn't a table or option: " ?name))))

(λ make-configuration [?flsproject invalid]
  (load-plugins (?. ?flsproject :plugins))
  (apply-default-configuration default-configuration ?flsproject nil nil invalid []))

(fn skip-whitespace [text pos]
  (or (text:find "[^%s]" pos) (+ (length text) 1)))

(fn scan-string-end [text pos]
  (var i (+ pos 1))
  (var found nil)
  (while (and (<= i (length text)) (not found))
    (let [ch (text:sub i i)]
      (if (= ch "\\")
          (set i (+ i 2))
          (= ch "\"")
          (set found (+ i 1))
          (set i (+ i 1)))))
  (or found (error "unterminated JSON string")))

(fn scan-token-end [text pos]
  (or (text:find "[%s,}%]]" pos) (+ (length text) 1)))

(var scan-value nil)

(fn scan-object [text pos]
  (var i (skip-whitespace text (+ pos 1)))
  (local children {})
  (if (= (text:sub i i) "}")
      (let [endpos (+ i 1)]
        (values {:value-start pos :value-end endpos :children children} endpos))
      (do
        (var finished false)
        (var endpos nil)
        (while (not finished)
          (let [kstart i
                kend (scan-string-end text i)
                key (json.decode (text:sub kstart (- kend 1)) 1)]
            (set i (skip-whitespace text kend))
            (set i (skip-whitespace text (+ i 1)))
            (let [(span next-pos) (scan-value text i)]
              (set span.key-start kstart)
              (set span.key-end kend)
              (tset children key span)
              (set i (skip-whitespace text next-pos))
              (let [ch (text:sub i i)]
                (if (= ch ",")
                    (set i (skip-whitespace text (+ i 1)))
                    (= ch "}")
                    (do
                      (set endpos (+ i 1))
                      (set finished true))
                    (error "invalid JSON object"))))))
        (values {:value-start pos :value-end endpos :children children} endpos))))

(fn scan-array [text pos]
  (var i (skip-whitespace text (+ pos 1)))
  (local items [])
  (if (= (text:sub i i) "]")
      (let [endpos (+ i 1)]
        (values {:value-start pos :value-end endpos :items items} endpos))
      (do
        (var finished false)
        (var endpos nil)
        (while (not finished)
          (let [(span next-pos) (scan-value text i)]
            (table.insert items span)
            (set i (skip-whitespace text next-pos))
            (let [ch (text:sub i i)]
              (if (= ch ",")
                  (set i (skip-whitespace text (+ i 1)))
                  (= ch "]")
                  (do
                    (set endpos (+ i 1))
                    (set finished true))
                  (error "invalid JSON array")))))
        (values {:value-start pos :value-end endpos :items items} endpos))))

(set scan-value
     (fn [text pos]
       (let [i (skip-whitespace text pos)
             ch (text:sub i i)]
         (if (= ch "{")
             (scan-object text i)
             (= ch "[")
             (scan-array text i)
             (= ch "\"")
             (let [endpos (scan-string-end text i)]
               (values {:value-start i :value-end endpos} endpos))
             (let [endpos (scan-token-end text i)]
               (values {:value-start i :value-end endpos} endpos))))))

(fn json-source-spans [text]
  (let [(ok result) (pcall scan-value text 1)]
    (when ok result)))

(fn find-span [root path]
  (accumulate [span root _ key (ipairs (or path []))]
    (when span
      (. (or (. span :children) {}) key))))

(fn locate-errors [text errors]
  (let [root (json-source-spans text)
        text-end (+ (length text) 1)]
    (each [_ err (ipairs errors)]
      (if err.byte
          (let [start (math.min (or err.byte 1) text-end)]
            (set err.bytestart start)
            (set err.byteend (math.min (+ start 1) text-end)))
          (let [span (find-span root err.path)
                start (math.min (or (?. span :value-start)
                                    (?. span :key-start)
                                    1)
                                text-end)
                finish (or (?. span :value-end)
                           (?. span :key-end)
                           text-end)
                finish (math.max start (math.min finish text-end))]
            (set err.bytestart start)
            (set err.byteend finish))))
    errors))

(fn decode-config [text]
  (let [(value pos err) (json.decode text 1 json.null)]
    (if err
        (values nil [{:message (.. config-file-name ": " err)
                      :byte pos}])
        (let [pos (or pos 1)
              tail (text:sub pos)
              nonspace (tail:find "%S")]
          (if nonspace
              (values nil [{:message (.. config-file-name ": unexpected trailing content after JSON value")
                            :byte (+ pos (- nonspace 1))}])
              (if (or (= value json.null)
                      (not= :table (type value))
                      (not= :object (?. (getmetatable value) :__jsontype)))
                  (values nil [{:message (.. config-file-name " must contain a JSON object")
                                :byte 1}])
                  (do
                    (set value.$schema nil)
                    (values value []))))))))

(fn validate-config-text [text]
  (let [(parsed parse-errors) (decode-config text)
        errors (or parse-errors [])
        configuration
        (make-configuration parsed
          (fn [msg _value _parent ?path]
            (table.insert errors {:message msg :path (or ?path [])})))]
    {:configuration configuration
     :errors (locate-errors text errors)}))

(λ validate-file [_server file]
  (validate-config-text file.text))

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

(fn find-existing-config [server names]
  (accumulate [found nil _ name (ipairs names) &until found]
    (let [uri (candidate-path server name)]
      (when (and uri (file-exists? server uri))
        uri))))

(fn flsproject-path [server]
  "The explicit --config path, or the root .flsproject.json when it exists."
  (if server.config-path
      (candidate-path server server.config-path)
      (find-existing-config server [config-file-name])))

(fn config-file? [uri]
  (utils.endswith uri config-file-name))

(fn legacy-config-path [server]
  (find-existing-config server legacy-config-file-names))

(fn queue-warning [server text]
  (table.insert server.queue (message.show-message text :WARN)))

(fn warn-legacy-config [server]
  (when (and (not server.legacy-config-warned?)
             (not (flsproject-path server)))
    (case (legacy-config-path server)
      legacy-uri
      (do
        (set server.legacy-config-warned? true)
        (queue-warning server
          (.. "fennel-ls no longer reads " (uri->path legacy-uri)
              "; migrate it to " config-file-name))))))

(λ reload [server ?config]
  ;; clear out macros from fennel
  (each [k (pairs fennel.macro-loaded)] (tset fennel.macro-loaded k nil))
  (docs.set-workspace! server)
  (let [validation
        (if ?config
            (let [errors []
                  configuration
                  (make-configuration ?config
                    (fn [msg _value _parent ?path]
                      (table.insert errors {:message msg :path (or ?path [])})))]
              {:configuration configuration :errors errors})
            (case-try (flsproject-path server)
              path (files.read-file server path)
              {: text} (validate-config-text text)
              (catch _ {:configuration (make-configuration nil #(queue-warning server $))
                        :errors []})))]
    (each [_ err (ipairs validation.errors)]
      (queue-warning server err.message))
    (set server.configuration validation.configuration)
    (warn-legacy-config server))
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
  (set server.legacy-config-warned? nil)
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
 : flsproject-path
 : config-file-name
 : config-file?
 : validate-file
 : validate-config-text
 : default-configuration}
