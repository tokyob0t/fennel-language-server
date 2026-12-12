"Workspace index
Compiles the project's Fennel files once and keeps their top-level definitions
available for cross-file features such as `workspace/symbol`, project-wide
references, and rename. The index is rebuilt lazily after a file or the
configuration changes."

(local fennel (require :fennel))
(local utils (require :fennel-ls.utils))
(local files (require :fennel-ls.files))
(local compiler (require :fennel-ls.compiler))
(local analyzer (require :fennel-ls.analyzer))
(local message (require :fennel-ls.message))
(local {: uri->path : path->uri} (require :fennel-ls.uri))

(local symbol-kind
  {:Function 12
   :Method 6
   :Variable 13
   :Field 8
   :Object 19})

(fn shell-quote [str]
  (.. "'" (str:gsub "'" "'\\''") "'"))

(fn files-on-disk [root]
  "Every source file under `root`, excluding generated and dependency trees."
  (let [command (.. "find " (shell-quote root)
                    " -type f \\( -name '*.fnl' -o -name '*.fnlm' \\)"
                    " -not -path '*/.git/*'"
                    " -not -path '*/.fennel-ls/*'"
                    " -not -path '*/node_modules/*'"
                    " 2>/dev/null")
        pipe (io.popen command)]
    (if pipe
        (let [output (pipe:read :*a)
              _ (pipe:close)]
          (icollect [path (output:gmatch "[^\n]+")]
            (path->uri path)))
        [])))

(fn source-file? [uri]
  (and (utils.endswith uri ".fnl")
       (not (utils.endswith uri "/flsproject.fnl"))
       (not (utils.endswith uri "/.flsproject.fnl"))
       (not (utils.endswith uri "/init-macros.fnl"))))

(fn discover [server]
  "Preloaded/open files win over disk discovery, so tests and buffers work
   without touching the filesystem."
  (let [uris {}
        add (fn [uri]
              (when (source-file? uri)
                (tset uris uri true)))]
    (each [uri (pairs (or server.preload {}))]
      (add uri))
    (each [uri (pairs (or server.files {}))]
      (add uri))
    (case server.root-uri
      root-uri (each [_ uri (ipairs (files-on-disk (uri->path root-uri)))]
                 (add uri)))
    (icollect [uri (pairs uris)] uri)))

(fn definition-kind [definition ?field?]
  (let [def definition.definition]
    (if (fennel.list? def)
        (if (or (fennel.sym? (. def 1) :fn)
                (fennel.sym? (. def 1) :lambda)
                (fennel.sym? (. def 1) :λ))
            (if ?field? symbol-kind.Method symbol-kind.Function)
            symbol-kind.Variable)
        (if (fennel.table? def)
            symbol-kind.Object
            (if ?field? symbol-kind.Field symbol-kind.Variable)))))

(fn entry [server file name definition ?container]
  (let [binding definition.binding
        range (message.ast->range server file binding)]
    (when range
      {:name name
       :kind (definition-kind definition ?container)
       :uri file.uri
       :range range
       :selectionRange range
       :containerName ?container
       :file file
       :binding binding
       :definition definition})))

(fn collect-fields [server file prefix definition entries seen depth]
  (when (and definition.fields (< depth 5) (not (. seen definition)))
    (tset seen definition true)
    (each [field-name field-definition (pairs definition.fields)]
      (when (and (= :string (type field-name)) field-definition.binding)
        (let [name (.. prefix "." field-name)]
          (table.insert entries
            (entry server file name field-definition prefix))
          (collect-fields server file name field-definition entries seen
                          (+ depth 1)))))))

(fn file-entries [server file]
  "Top-level definitions and their fields, in source order."
  (let [entries []
        scope-definitions (?. file :definitions-by-scope file.scope)]
    (when scope-definitions
      (each [name definition (pairs scope-definitions)]
        (when (and definition.binding
                   (not= name "_")
                   (or (fennel.sym? definition.binding)
                       (fennel.multi-sym? definition.binding)))
          (table.insert entries
            (entry server file name definition))
          (collect-fields server file name definition entries {} 0))))
    (table.sort entries
      (fn [a b]
        (or (< a.range.start.line b.range.start.line)
            (and (= a.range.start.line b.range.start.line)
                 (< a.range.start.character b.range.start.character)))))
    entries))

(λ initialize [server]
  (set server.index {:dirty? true
                     :files {}
                     :symbols []}))

(λ invalidate! [server]
  (when server.index
    (set server.index.dirty? true)
    (set server.index.symbols [])))

(λ invalidate-uri! [server uri]
  (when server.index
    (tset server.index.files uri nil)
    (set server.index.dirty? true)))

(λ rebuild! [server]
  (let [index (or server.index
                  (do (initialize server) server.index))
        compiled {}
        symbols []]
    (each [_ uri (ipairs (discover server))]
      (case (files.get-by-uri server uri)
        file (do
               (compiler.compile server file)
               (tset compiled uri file)
               (each [_ item (ipairs (file-entries server file))]
                 (table.insert symbols item)))))
    (set index.files compiled)
    (set index.symbols symbols)
    (set index.dirty? false)
    symbols))

(λ ensure! [server]
  (if (and server.index (not server.index.dirty?))
      server.index
      (do (rebuild! server) server.index)))

(λ all-files [server]
  (let [index (ensure! server)]
    (icollect [_ file (pairs index.files)] file)))

(fn last-segment [symbol]
  (let [parts (utils.multi-sym-split (tostring symbol))]
    (. parts (length parts))))

(fn ast-key [ast]
  (let [start (utils.get-ast-info ast :bytestart)
        stop (utils.get-ast-info ast :byteend)]
    (when (and start stop)
      (.. start ":" stop))))

(fn result-key [result]
  (when result
    (let [uri (?. result :file :uri)
          ast (or result.binding result.definition)
          key (and ast (ast-key ast))]
      (when (and uri key)
        (.. uri ":" key)))))

(fn target-keys [target]
  (let [keys {}]
    (each [_ result (ipairs [target.early target.full])]
      (case (result-key result)
        key (tset keys key true)))
    keys))

(fn same-target? [keys result]
  (case (result-key result)
    key (. keys key)))

(λ references [server file symbol byte]
  "References to the definition at `symbol`, including its declaration.
   Returns `{:declarations [...] :references [{:file :symbol} ...]}`."
  (let [target {:early (analyzer.find-nearest-definition server file symbol byte)
                :full (analyzer.search server file symbol
                                       {:stop-early? false} {:byte byte})}
        keys (target-keys target)
        name (last-segment (or (?. target :early :binding) symbol))
        references []
        declarations []]
    (let [seen {}]
      (each [_ result (ipairs [target.early target.full])]
        (let [key (result-key result)]
          (when (and result result.binding result.file key (not (. seen key)))
            (tset seen key true)
            (table.insert declarations {:file result.file :symbol result.binding})))))
    (each [_ other (ipairs (all-files server))]
      (each [reference _ (pairs other.references)]
        (when (. other.lexical reference)
          (let [early (. other.references reference :target)]
          (if (same-target? keys early)
              (table.insert references {:file other :symbol reference})
              (when (= name (last-segment reference))
                (let [full (analyzer.search server other reference
                                            {:stop-early? false} {})]
                    (when (same-target? keys full)
                      (table.insert references {:file other :symbol reference})))))))))
    {: declarations : references}))

(λ workspace-symbols [server query]
  (let [index (ensure! server)
        query (and query (query:lower))
        symbols []]
    (each [_ item (ipairs index.symbols)]
      (when (or (not query)
                (= "" query)
                (string.find (item.name:lower) query 1 true))
        (table.insert symbols
          {:name item.name
           :kind item.kind
           :location {:uri item.uri :range item.range}
           :containerName item.containerName})))
    (table.sort symbols #(< $1.name $2.name))
    symbols))

{: initialize
 : invalidate!
 : invalidate-uri!
 : ensure!
 : all-files
 : references
 : workspace-symbols}
