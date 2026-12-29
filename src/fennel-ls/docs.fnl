"Docs

Handles grabbing the documentation from sources other than fennel code;
* Lua Standard Library (generated from the lua manuals)
* Fennel's special forms and macros (taken from internal `fennel.compiler` API)
* external user docsets (from the user's filesystem)"

(local {: path-join} (require :fennel-ls.utils))
(local {: uri->path} (require :fennel-ls.uri))
(local fennel (require :fennel))
(local {:metadata METADATA
        :scopes {:global {:specials SPECIALS
                          :macros MACROS}
                 :compiler compiler-scope}}
  (require :fennel.compiler))
(local reference-docs (require :fennel-ls.docs.generated.reference))

(local docset-exts [".lua" ".fnl"])
(local data-dir (path-join (or (os.getenv "XDG_DATA_HOME")
                             (path-join (or (os.getenv "HOME") "") ".local/share"))
                  "fennel-ls/docsets/"))
(local workspace-docset-dir-name ".fennel-ls/docsets/")

(fn with-reference-docs [name metadata]
  (let [override (. reference-docs name)]
    (if override
        (let [merged {}]
          (each [key value (pairs (or metadata {}))]
            (tset merged key value))
          (each [key value (pairs override)]
            (tset merged key value))
          merged)
        metadata)))

(local specials
  (collect [name value (pairs SPECIALS)]
    name {:binding name :metadata (with-reference-docs name (. METADATA value))}))

(local macros*
  (let [docs (collect [name value (pairs MACROS)]
               name {:binding name :metadata (with-reference-docs name (. METADATA value))})]
    (when (. reference-docs :where)
      (set docs.where {:binding "where"
                       :metadata (with-reference-docs "where" {})}))
    docs))

(local lua-versions
       {:lua5.1 (require :fennel-ls.docs.generated.lua51)
        :lua5.2 (require :fennel-ls.docs.generated.lua52)
        :lua5.3 (require :fennel-ls.docs.generated.lua53)
        :lua5.4 (require :fennel-ls.docs.generated.lua54)
        :lua5.5 (require :fennel-ls.docs.generated.lua55)
        :union {}})

;; aliases
(set lua-versions.lua51 (. lua-versions "lua5.1"))
(set lua-versions.lua52 (. lua-versions "lua5.2"))
(set lua-versions.lua53 (. lua-versions "lua5.3"))
(set lua-versions.lua54 (. lua-versions "lua5.4"))
(set lua-versions.lua55 (. lua-versions "lua5.5"))

(fn get-lua-version [version]
  (or (. lua-versions version) lua-versions.lua55))

;; work around a mistake in Lua's own manual
(set lua-versions.lua51.package.fields.config
     lua-versions.lua52.package.fields.config)

;; deprecated but not removed
(each [_ f (ipairs [:atan2 :cosh :sinh :tanh :pow :frexp :ldexp])]
  (set (. lua-versions.lua53.math.fields f) (. lua-versions.lua52.math.fields f)))

(set lua-versions.lua53.bit32 lua-versions.lua52.bit32)

(each [_ version (pairs lua-versions)]
  (each [k v (pairs version)]
    (set (. lua-versions.union k) v)))

(set lua-versions.intersection
     (collect [k v (pairs lua-versions.lua51)]
       (if (. lua-versions.lua55 k) (values k v))))

(var libraries {}) ;; path -> loaded docset
(var workspace-root-uri nil)
(var workspace-docsets {})

(fn shell-quote [str]
  (.. "'" (str:gsub "'" "'\\''") "'"))

(fn read-file [path]
  (case (io.open path "r")
    file (let [text (file:read :*a)]
           (file:close)
           text)
    _ nil))

(fn file-exists? [path]
  (let [file (io.open path "r")]
    (when file
      (file:close)
      true)))

(fn global-docset-path [name]
  (accumulate [found nil _ ext (ipairs docset-exts) &until found]
    (let [path (.. data-dir name ext)]
      (when (file-exists? path)
        path))))

(fn workspace-docset-dir [?root-uri]
  (when ?root-uri
    (path-join (uri->path ?root-uri) workspace-docset-dir-name)))

(fn list-files [directory]
  (let [pipe (io.popen (.. "find " (shell-quote directory)
                           " -maxdepth 1 -type f 2>/dev/null"))]
    (if pipe
        (let [output (pipe:read :*a)
              _ (pipe:close)]
          (icollect [line (output:gmatch "[^\n]+")] line))
        [])))

(λ discover [?root-uri]
  "Map of library name -> path for docsets in `<project>/.fennel-ls/docsets/`.
   `.lua` wins over `.fnl` when both exist."
  (let [directory (workspace-docset-dir ?root-uri)
        result {}]
    (when directory
      (each [_ path (ipairs (list-files directory))]
        (let [base (or (path:match "([^/\\]+)$") path)
              ext (base:match "%.([^.]+)$")
              name (base:gsub "%.[^.]+$" "")]
          (when (and (or (= ext "lua") (= ext "fnl"))
                     (not= "" name))
            (when (or (= ext "lua") (not (. result name)))
              (tset result name path))))))
    result))

(λ set-workspace! [server]
  (set workspace-root-uri (?. server :root-uri))
  (set workspace-docsets (discover workspace-root-uri))
  nil)

(λ load-library [path]
  (case (read-file path)
    text
    (let [extension (or (path:match "%.([^.]+)$") "")
          (ok? docs)
          (if (= extension "fnl")
              (pcall fennel.eval text {:filename path})
              (let [(ok? loader) (pcall fennel.load-code text {})]
                (if ok?
                    (pcall loader)
                    (values false loader))))]
      (if (and ok? (= :table (type docs)))
          docs
          {:status :not-found
           :msg (string.format "Could not load docset at %s: %s"
                               path
                               (tostring docs))}))
    _ {:status :not-found
       :msg (string.format "Could not read docset at %s" path)}))

(λ get-library [server name]
  (let [path (or (?. server :docset-paths name)
                 (global-docset-path name))]
    (if path
        (or (. libraries path)
            (let [docs (load-library path)]
              (tset libraries path docs)
              docs))
        {:status :not-found
         :msg (string.format "Could not find docset for library %s in %s or %s\nSee %s"
                             name
                             (or (workspace-docset-dir workspace-root-uri)
                                 "(no workspace)")
                             data-dir
                             "https://dev.fennel-lang.org/wiki/LanguageServer")})))

(fn library-names [server]
  "Auto-discovered workspace docsets plus explicitly enabled libraries."
  (let [names []]
    (if server.docset-libraries
        (each [name (pairs server.docset-libraries)]
          (table.insert names name))
        (each [name enabled? (pairs (or (?. server :configuration :libraries) {}))]
          (when enabled?
            (table.insert names name))))
    names))

(λ reload [server]
  "Resolve the effective docsets for the current workspace. Workspace docsets
   are enabled automatically unless explicitly set to false in :libraries."
  (set libraries {})
  (let [configured (or (?. server :configuration :libraries) {})
        paths {}
        names {}]
    (each [name path (pairs workspace-docsets)]
      (when (not= false (. configured name))
        (tset paths name path)
        (tset names name true)))
    (each [name enabled? (pairs configured)]
      (when enabled?
        (tset names name true)
        (when (not (. paths name))
          (case (global-docset-path name)
            path (tset paths name path)))))
    (set server.docset-paths paths)
    (set server.docset-libraries names))
  nil)

(fn get-all-globals [server]
  (let [result []]
    (each [_ name (ipairs (library-names server))]
      (case (get-library server name)
        {:status :not-found} nil
        docs (each [global-name (pairs docs)]
               (table.insert result global-name))))
    (each [global-name (pairs (get-lua-version server.configuration.lua-version))]
      (table.insert result global-name))
    result))

(fn get-library-global [server global-name]
  (accumulate [g nil _ name (ipairs (library-names server)) &until g]
    (case (get-library server name)
      {:status :not-found} nil
      docs (. docs global-name))))

(fn get-global [server ?scope global-name]
  (or (get-library-global server global-name)
      (. (get-lua-version server.configuration.lua-version) global-name)
      (if (do (var x ?scope)
             (while (and x (not= x compiler-scope))
               (set x x.parent))
             (= x compiler-scope))
        (. (require :fennel-ls.docs.generated.compiler-env) global-name))))

(local literals
  {:nil {:definition (fennel.sym :nil)
         :metadata {:fnl/docstring "Represents the absence of a useful value."
                    :fls/itemKind "Keyword"}}
   :true {:definition true
          :metadata {:fnl/docstring "A boolean value representing truth."
                     :fls/itemKind "Keyword"}}
   :false {:definition false
           :metadata {:fnl/docstring "A boolean value representing falsehood."
                      :fls/itemKind "Keyword"}}
   :.nan {:definition .nan
          :metadata {:fnl/docstring "NaN"
                     :fls/itemKind "Constant"}}
   :.inf {:definition .inf
          :metadata {:fnl/docstring "inf"
                     :fls/itemKind "Constant"}}})

(fn get-builtin [_server builtin-name]
  (or (. specials builtin-name)
      (. macros* builtin-name)
      (. literals builtin-name)))

(λ validate-lua-version [lua-version invalid]
  (case (. lua-versions lua-version)
   version_ lua-version
   _ (invalid (.. "fennel-ls doesn't know about lua version "
                  lua-version
                  "\nThe known versions are: "
                  (fennel.view (doto (icollect [k (pairs lua-versions)] k)
                                     table.sort))))))

(fn known-lua-versions []
  (doto (icollect [k (pairs lua-versions)] k)
    table.sort))

(λ validate-libraries [libraries invalid]
  (collect [library-name enabled? (pairs libraries)]
    (if (not= :boolean (type enabled?))
        (do
          (invalid (.. "library setting for " library-name " must be a boolean"))
          (values library-name false))
        (not enabled?)
        (values library-name false)
        (if (or (. workspace-docsets library-name)
                (global-docset-path library-name))
            (values library-name true)
            (do
              (invalid (.. "Could not find docset for library " library-name
                           " in " (or (workspace-docset-dir workspace-root-uri)
                                     "(no workspace)")
                           " or " data-dir
                           "\nSee https://dev.fennel-lang.org/wiki/LanguageServer"))
              (values library-name false))))))

{: get-global
 : get-builtin
 : get-all-globals
 : set-workspace!
 : reload
 : validate-lua-version
 : validate-libraries
 : known-lua-versions
 : literals}
