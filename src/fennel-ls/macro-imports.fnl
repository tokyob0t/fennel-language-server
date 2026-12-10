"Macro imports
Discovers macro modules on `macro-path`, caches their exported macro names, and
only reloads a module when it changes."

(local utils (require :fennel-ls.utils))
(local {: uri->path} (require :fennel-ls.uri))
(local files (require :fennel-ls.files))
(local compiler (require :fennel-ls.compiler))
(local analyzer (require :fennel-ls.analyzer))
(local navigate (require :fennel-ls.navigate))

(fn shell-quote [str]
  (.. "'" (str:gsub "'" "'\\''") "'"))

(fn files-under [directory name]
  (let [pipe (io.popen (.. "find " (shell-quote directory)
                           " -type f -name " (shell-quote (.. "*" name))
                           " 2>/dev/null"))]
    (if pipe
        (let [output (pipe:read :*a)
              _ (pipe:close)]
          (icollect [line (output:gmatch "[^\n]+")] line))
        [])))

(fn macro-file-name? [path]
  (let [base (or (path:match "([^/\\]+)$") path)]
    (or (utils.endswith base ".fnlm")
        (= "init-macros.fnl" base))))

(fn macro-pattern? [segment]
  (or (segment:find "%.fnlm")
      (segment:find "init%-macros%.fnl")))

(fn compute-module-names [server]
  (let [root (if server.root-uri (uri->path server.root-uri) "")
        macro-path (or (?. server :configuration :macro-path) "")
        modules []
        seen {}]
    (each [segment (macro-path:gmatch "[^;]+")]
      (when (macro-pattern? segment)
        (let [question (segment:find "?" 1 true)]
          (when question
            (let [prefix (segment:sub 1 (- question 1))
                  suffix (segment:sub (+ question 1))
                  directory (if (= "" prefix)
                                root
                                (utils.path-join root prefix))
                  base (or (suffix:match "([^/\\]+)$") "")
                  name (if (= "" base) "*" (.. "*" base))]
              (each [_ path (ipairs (files-under directory name))]
                (when (macro-file-name? path)
                  (let [relative (-?> path
                                      (: :sub (+ 1 (length directory)))
                                      (: :gsub "^[\\/]+" ""))
                        module (and relative
                                    (utils.endswith relative suffix)
                                    (-> (relative:sub 1 (- (length relative)
                                                           (length suffix)))
                                        (: :gsub "[\\/]" ".")))]
                    (when (and module
                               (not= "" module)
                               (not (module:find "^%."))
                               (not (. seen module)))
                      (set (. seen module) true)
                      (table.insert modules module))))))))))
    modules))

(λ module-names [server]
  (let [key (.. (or server.root-uri "") "|"
                (or (?. server :configuration :macro-path) ""))]
    (if (and (= key server.macro-import-modules-key)
             server.macro-import-modules)
        server.macro-import-modules
        (let [names (compute-module-names server)]
          (set server.macro-import-modules-key key)
          (set server.macro-import-modules names)
          names))))

(fn load-exports [server module]
  (case (files.get-by-module server module true)
    file
    (do
      (compiler.compile server file)
      (when file.uri
        (let [uris (or server.macro-import-uris
                       (do
                         (set server.macro-import-uris {})
                         server.macro-import-uris))]
          (tset uris file.uri module)))
      (when (and file.ast (> (length file.ast) 0))
      (let [definition (analyzer.search server file
                                        (. file.ast (length file.ast))
                                        {}
                                        {})
            names []]
        (case definition
          def (each [field _ (navigate.iter-fields server def)]
                (when (utils.valid-sym-field? (tostring field))
                  (table.insert names (tostring field)))))
        names)))
    _ nil))

(λ exports [server module]
  (let [cache (or server.macro-import-exports
                  (do
                    (set server.macro-import-exports {})
                    server.macro-import-exports))]
    (case (. cache module)
      cached cached
      _ (let [names (load-exports server module)]
          (set (. cache module) (or names false))
          names))))

(λ invalidate-exports! [server]
  (set server.macro-import-exports nil)
  nil)

(λ invalidate-uri! [server uri]
  "Drop only the exports of the module backed by `uri`."
  (when (and server.macro-import-exports server.macro-import-uris)
    (case (. server.macro-import-uris uri)
      module (tset server.macro-import-exports module nil)))
  nil)

(λ invalidate! [server]
  (invalidate-exports! server)
  (set server.macro-import-modules nil)
  (set server.macro-import-modules-key nil)
  (when server.macro-modules
    (each [module (pairs server.macro-modules)]
      (tset server.macro-modules module nil)))
  ;; force a fresh compile even if the file object was already analyzed
  (each [_ file (pairs (or server.files {}))]
    (when (or (?. file :macro-file?)
              (and file.uri (utils.endswith file.uri ".fnlm")))
      (set file.ast nil)))
  nil)

(λ macro-file? [file]
  (or (utils.endswith file.uri ".fnlm")
      (let [first-line (or (file.text:match "^[^\n]*") "")]
        (= ";; fennel-ls: macro-file"
           (first-line:gsub "\r$" "")))))

(λ candidates [server prefix]
  (let [result []]
    (each [_ module (ipairs (module-names server))]
      (case (exports server module)
        (where names (= :table (type names)))
        (each [_ name (ipairs names)]
          (when (and (= prefix (name:sub 1 (length prefix)))
                     (utils.valid-sym-field? name)
                     (not (name:find "^%d")))
            (table.insert result {: name : module})))))
    result))

{: module-names
 : exports
 : candidates
 : macro-file?
 : invalidate-exports!
 : invalidate-uri!
 : invalidate!}
