(local faith (require :faith))
(local macro-imports (require :fennel-ls.macro-imports))
(local {: create-client} (require :test.utils))

(fn write-file! [path contents]
  (with-open [file (assert (io.open path "w"))]
    (file:write contents)))

(fn make-macro-tree []
  (let [dir (os.tmpname)]
    (os.remove dir)
    (os.execute (.. "mkdir -p \"" dir "\""))
    (write-file! (.. dir "/macros.fnlm")
                 "{:my-macro (fn [x] x) :other (fn [x] x)}")
    (write-file! (.. dir "/more.fnlm")
                 "{:more-macro (fn [x] x)}")
    dir))

(fn find-auto [items label]
  (accumulate [found nil _ item (ipairs items) &until found]
    (if (and (= item.label label) item.additionalTextEdits)
        item)))

(fn completion [source config]
  (let [{: client : uri : cursor} (create-client source nil config)
        [message] (client:completion uri cursor)]
    {:client client
     :uri uri
     :items (or (?. message :result :items) message.result)}))

(fn test-auto-import-macro []
  (let [dir (make-macro-tree)
        config {:macro-path (.. dir "/?.fnlm")}
        {: items} (completion {:main.fnl "(my-macro|)"} config)
        item (find-auto items "my-macro")]
    (faith.is item)
    (faith.= "(import-macros {: my-macro} :macros)" item.detail)
    (faith.= "(import-macros {: my-macro} :macros)\n"
             (. item.additionalTextEdits 1 :newText))
    (os.execute (.. "rm -rf \"" dir "\"")))
  nil)

(fn test-skips-macros-already-in-scope []
  (let [dir (make-macro-tree)
        config {:macro-path (.. dir "/?.fnlm")}
        source "(import-macros {: my-macro} :macros)\n(my-macro|)"
        {: items} (completion {:main.fnl source} config)]
    (faith.= nil (find-auto items "my-macro"))
    (os.execute (.. "rm -rf \"" dir "\"")))
  nil)

(fn test-skips-local-macro []
  (let [dir (make-macro-tree)
        config {:macro-path (.. dir "/?.fnlm")}
        {: items} (completion {:main.fnl "(macro my-macro [x] x)\n(my-macro|)"} config)]
    (faith.= nil (find-auto items "my-macro"))
    (os.execute (.. "rm -rf \"" dir "\"")))
  nil)

(fn test-only-in-call-position []
  (let [dir (make-macro-tree)
        config {:macro-path (.. dir "/?.fnlm")}
        {: items} (completion {:main.fnl "my-macro|"} config)]
    (faith.= nil (find-auto items "my-macro"))
    (os.execute (.. "rm -rf \"" dir "\"")))
  nil)

(fn test-cache-and-invalidation []
  (let [dir (make-macro-tree)
        config {:macro-path (.. dir "/?.fnlm")}
        {: client : uri} (completion {:main.fnl "(my-macro|)"} config)
        server client.server
        macro-uri (.. "file://" dir "/macros.fnlm")
        first (macro-imports.exports server "macros")
        other (macro-imports.exports server "more")]
    (faith.is first)
    (faith.is (rawequal first (macro-imports.exports server "macros")))
    (faith.is (rawequal other (macro-imports.exports server "more")))
    (faith.is (rawequal (macro-imports.module-names server)
                        (macro-imports.module-names server)))
    ;; a change to the macro module invalidates the export cache
    (client:open-file! macro-uri "{:other (fn [x] x)}")
    (client:change-text! macro-uri [{:text "{:other (fn [x] x)}"}])
    (faith.= nil (. server.macro-import-exports "macros"))
    (let [names (macro-imports.exports server "macros")]
      (faith.is (accumulate [found false _ name (ipairs (or names [])) &until found]
                  (= name "other")))
      (faith.= nil (accumulate [found nil _ name (ipairs (or names [])) &until found]
                     (if (= name "my-macro") name)))
      ;; unchanged modules keep their cached exports
      (faith.is (rawequal other (macro-imports.exports server "more"))))
    ;; saving also drops the module list and export caches
    (client:did-save macro-uri)
    (faith.= nil server.macro-import-modules)
    (faith.= nil server.macro-import-exports)
    (client:change-text! uri [{:text "(other)"}])
    (let [[message] (client:completion uri {:line 0 :character 6})
          items (or (?. message :result :items) message.result)]
      (faith.is (find-auto items "other")))
    (os.execute (.. "rm -rf \"" dir "\"")))
  nil)

{: test-auto-import-macro
 : test-skips-macros-already-in-scope
 : test-skips-local-macro
 : test-only-in-call-position
 : test-cache-and-invalidation}
