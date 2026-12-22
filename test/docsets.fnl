(local faith (require :faith))
(local config (require :fennel-ls.config))
(local docs (require :fennel-ls.docs))

(fn write-file! [path contents]
  (with-open [file (assert (io.open path "w"))]
    (file:write contents)))

(fn make-workspace [docset-files ?flsproject]
  (let [dir (os.tmpname)]
    (os.remove dir)
    (os.execute (.. "mkdir -p \"" dir "/.fennel-ls/docsets\""))
    (each [name contents (pairs docset-files)]
      (write-file! (.. dir "/.fennel-ls/docsets/" name) contents))
    (when ?flsproject
      (write-file! (.. dir "/.flsproject.json") ?flsproject))
    dir))

(fn initialize [dir]
  (let [server {}]
    (config.initialize server
                       {:capabilities {:general {:positionEncodings [:utf-8]}}
                        :clientInfo {:name "fennel-ls"}
                        :rootUri (.. "file://" dir)})
    server))

(fn test-fnl-docset []
  (let [dir (make-workspace
              {"nvim.fnl" "{:vim {:binding \"vim\" :metadata {:fnl/docstring \"Neovim API\" :fls/itemKind \"Module\"}}}"})
        server (initialize dir)]
    (faith.= true (. server.docset-libraries :nvim))
    (faith.= "vim" (?. (docs.get-global server nil :vim) :binding))
    (faith.is (accumulate [found false _ name (ipairs (docs.get-all-globals server)) &until found]
                (= name "vim")))
    (os.execute (.. "rm -rf \"" dir "\"")))
  nil)

(fn test-lua-docset []
  (let [dir (make-workspace
              {"hello.lua" "return {hello = {binding = \"hello\", metadata = {[\"fnl/docstring\"] = \"hi\"}}}"
               })
        server (initialize dir)]
    (faith.= true (. server.docset-libraries :hello))
    (faith.= "hello" (?. (docs.get-global server nil :hello) :binding))
    (os.execute (.. "rm -rf \"" dir "\"")))
  nil)

(fn test-workspace-wins-over-global []
  ;; test/data has a global `external` docset; the workspace one must win
  (let [dir (make-workspace
              {"external.fnl" "{:translate {:binding \"translate\" :metadata {:fnl/docstring \"workspace version\"}}}"}
              "{\"libraries\": {\"external\": true}}")
        server (initialize dir)
        binding (docs.get-global server nil :translate)]
    (faith.= "workspace version" (?. binding :metadata :fnl/docstring))
    ;; no warning: validation found the workspace docset
    (faith.= [] server.queue)
    (os.execute (.. "rm -rf \"" dir "\"")))
  nil)

(fn test-opt-out []
  (let [dir (make-workspace
              {"nvim.fnl" "{:vim {:binding \"vim\"}}"}
              "{\"libraries\": {\"nvim\": false}}")
        server (initialize dir)]
    (faith.= nil (. server.docset-libraries :nvim))
    (faith.= nil (docs.get-global server nil :vim))
    (os.execute (.. "rm -rf \"" dir "\"")))
  nil)

(fn test-missing-library-warns []
  (let [dir (make-workspace {} "{\"libraries\": {\"nope\": true}}")
        server (initialize dir)
        [warning] server.queue]
    (faith.= "window/showMessage" warning.method)
    (faith.match "Could not find docset for library nope" (?. warning :params :message))
    (os.execute (.. "rm -rf \"" dir "\"")))
  nil)

{: test-fnl-docset
 : test-lua-docset
 : test-workspace-wins-over-global
 : test-opt-out
 : test-missing-library-warns}
