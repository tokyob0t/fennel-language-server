"Completion

LSP Spec:
> * to achieve consistency across languages and to honor different clients
>   usually the client is responsible for filtering and sorting. This has also
>   the advantage that client can experiment with different filter and sorting
>   models.

Because of this, fennel-ls' job in completions is to report every single
possible completion, without being clever about filtering. To do this, we
iterate over the current scope, and recursively explore every field of every
variable.

This creates large completion messages, so we have an optimization trick:

LSP says that clients need to support resolving documentation/detail for
completion items lazily. This lazy resolution is very important because we
can skip sending the documentation for every possible completion until client
until it asks for each one. The documentation ends up being significantly more
than half of the completion response.

Although clients always support this lazy resolution, fennel-ls can only provide
it if it receives enough information in the completionItem/resolve request to
actually recover the original completion. If the client supports both
CompletionClientCapabilites.completionList.itemDefaults.editRange and
CompletionClientCapabilites.completionList.itemDefaults.data, then we can ask
the client to forward information to the resolve request by setting the `data`
to {: uri : byte}. When this capability exists,
`server.client-capable-of-good-completions?` is set to true and we report that
we support completionItem/resolve."

(local fennel (require :fennel))
(local {:metadata METADATA} (require :fennel.compiler))

(local files (require :fennel-ls.files))
(local utils (require :fennel-ls.utils))
(local analyzer (require :fennel-ls.analyzer))
(local message (require :fennel-ls.message))
(local format (require :fennel-ls.formatter))
(local navigate (require :fennel-ls.navigate))
(local compiler (require :fennel-ls.compiler))
(local docs (require :fennel-ls.docs))
(local macro-imports (require :fennel-ls.macro-imports))
(local {: path->uri : uri->path} (require :fennel-ls.uri))

(local snippets
  {"fn" "fn ${1:name} [${2:args}] ${3:body}"
   "λ" "λ [${1:args}] ${2:body}"
   "lambda" "lambda [${1:args}] ${2:body}"})

(fn shell-quote [str]
  (.. "'" (str:gsub "'" "'\\''") "'"))

(fn files-under [directory name]
  "Files below `directory` whose name matches the shell pattern `*name`."
  (let [pipe (io.popen (.. "find " (shell-quote directory)
                           " -type f -name " (shell-quote (.. "*" name))
                           " 2>/dev/null"))]
    (if pipe
        (let [output (pipe:read :*a)
              _ (pipe:close)]
          (icollect [line (output:gmatch "[^\n]+")] line))
        [])))

(fn module-language [uri]
  (if (utils.endswith uri ".lua") :lua :fnl))

(fn namespace-prefixes [module]
  (let [parts (icollect [part (module:gmatch "[^.]+")] part)]
    (fcollect [i 1 (- (length parts) 1)]
      (table.concat parts "." 1 i))))

(fn compute-module-entries [server]
  "Enumerate the modules and namespaces reachable through `fennel-path` and
   `package-path`. Patterns without a `?` placeholder cannot name a module and
   are skipped."
  (let [root (if server.root-uri (uri->path server.root-uri) "")
        paths (.. (or server.configuration.fennel-path "") ";"
                  (or server.configuration.package-path ""))
        files []
        seen {}
        folder-paths {}
        folders {}]
    (each [segment (paths:gmatch "[^;]+")]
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
              (let [relative (-?> path
                                  (: :sub (+ 1 (length directory)))
                                  (: :gsub "^[\\/]+" ""))
                    module (and relative
                                (utils.endswith relative suffix)
                                (-> (relative:sub 1 (- (length relative) (length suffix)))
                                    (: :gsub "[\\/]" ".")))]
                (when (and module
                           (not= "" module)
                           (not (module:find "^%."))
                           (not (. seen module)))
                  (set (. seen module) true)
                  (table.insert files
                                {: module
                                 :uri (path->uri path)
                                 :kind :File
                                 :language (module-language path)})
                  (each [_ namespace (ipairs (namespace-prefixes module))]
                    (set (. folders namespace) true)
                    (when (not (. folder-paths namespace))
                      (tset folder-paths namespace
                            (utils.path-join directory (namespace:gsub "%." utils.path-sep))))))))))))
    (let [entries (icollect [_ entry (ipairs files)] entry)]
      (each [namespace _ (pairs folders)]
        (when (not (. seen namespace))
          (table.insert entries {:module namespace
                                 :uri (path->uri (. folder-paths namespace))
                                 :kind :Folder})))
      (table.sort entries (fn [a b] (< a.module b.module)))
      entries)))

(λ list-module-entries [server]
  "Cached modules and namespaces; invalidated on config reload and on save."
  (let [key (.. (or server.root-uri "") "|" server.configuration.fennel-path "|"
                (or server.configuration.package-path ""))]
    (if (and (= key server.module-list-key) server.module-list)
        server.module-list
        (let [entries (compute-module-entries server)]
          (set server.module-list-key key)
          (set server.module-list entries)
          entries))))

(λ list-modules [server]
  "Cached list of file-backed module names."
  (icollect [_ entry (ipairs (list-module-entries server))]
    (when (= :File entry.kind)
      entry.module)))

(λ module-definition [server module-name ?field]
  "Resolve a macro module's exported value, or one of its fields."
  (case (files.get-by-module server module-name true)
    newfile (do
              (compiler.compile server newfile)
              (analyzer.search server newfile
                               (. newfile.ast (length newfile.ast))
                               {}
                               (if ?field {:stack [?field]} {})))))

(local preview-line-limit 20)
(local preview-byte-limit 2000)

(fn preview-lines [text limit]
  (var start 1)
  (var count 0)
  (let [lines []]
    (while (and (<= start (length text)) (< count limit))
      (let [newline (text:find "\n" start true)
            finish (or (and newline (- newline 1)) (length text))
            line (text:sub start finish)]
        (table.insert lines (pick-values 1 (line:gsub "\r$" "")))
        (set count (+ count 1))
        (if newline
            (set start (+ newline 1))
            (set start (+ (length text) 1)))))
    (table.concat lines "\n")))

(fn file-preview [server uri]
  (case (files.get-by-uri server uri)
    file (let [text file.text
               limit (math.min (length text) preview-byte-limit)
               body (preview-lines (text:sub 1 limit) preview-line-limit)]
           (if (< limit (length text))
               (.. body "\n...")
               body))
    _ nil))

(fn module-documentation [server uri kind language]
  (if (= :Folder kind)
      {:kind "markdown" :value uri}
      (let [language (or language (module-language uri))
            block (.. "```" (if (= :lua language) "lua" "fennel") "\n"
                      (or (file-preview server uri) "")
                      "\n```")]
        {:kind "markdown" :value (.. uri "\n\n---\n\n" block)})))

(fn module-parent [module-prefix]
  (var dot nil)
  (for [i (length module-prefix) 1 -1]
    (when (and (not dot) (= "." (module-prefix:sub i i)))
      (set dot i)))
  (if dot
      (module-prefix:sub 1 (- dot 1))
      ""))

(fn module-direct-child? [base module-name]
  (if (= "" base)
      (and (not= "" module-name) (not (module-name:find "%.")))
      (let [prefix (.. base ".")
            prefix-length (length prefix)
            rest (module-name:sub (+ prefix-length 1))]
        (and (= prefix (module-name:sub 1 prefix-length)) (not= "" rest)
             (not (rest:find "%."))))))

(λ textDocument/completion [server _send {: position :textDocument {: uri}}]
  ;; get the file
  (let [file (files.get-by-uri server uri)
        ;; find where the cursor is
        byte (utils.position->byte file.text position server.position-encoding)
        ;; create a brand new file
        file {:text (.. (file.text:sub 1 (- byte 1)) "|" (file.text:sub byte)) :uri file.uri}
        _ (compiler.compile server file)
        ;; find what ast objects are under the cursor
        (symbol parents) (analyzer.find-symbol server file byte)
        ;; check what context I'm in
        in-call-position? (or (and (fennel.list? (. parents 1))
                                   (= symbol (. parents 1 1)))
                              (accumulate [?find nil ast (pairs file.calls)
                                           &until ?find]
                                (= (. ast 1) symbol)))
        ;; find the first parent that contains a scope
        scope (or (. file.scopes symbol)
                  (accumulate [?find nil _ parent (ipairs parents) &until ?find]
                    (. file.scopes parent))
                  file.scope)
        range (case (message.ast->range server file symbol)
                r (do (set r.end.character (- r.end.character 1)) r)
                _ {:start position :end position})
        results []]

    (fn add-completion! [name definition ?kind]
      (when (and symbol (not= name (tostring symbol)))
        (let [item (format.completion-item-format server name definition range ?kind)
              snippet (and server.client-capable-of-snippets? (. snippets (tostring name)))]
          (when snippet
            (set item.insertText snippet)
            (set item.insertTextFormat 2)
            ;; clients without itemDefaults.editRange get an explicit textEdit
            (when item.textEdit
              (set item.textEdit.newText snippet)))
          (table.insert results item))))

    (fn list-index [items value]
      (accumulate [found nil i item (ipairs items) &until found]
        (when (rawequal item value) i)))

    (fn pattern-position? [form node]
      (and (fennel.list? form) (fennel.sym? (. form 1))
           (case (list-index form node)
             index (let [head (tostring (. form 1))]
                     (case head
                       (where (or :case :match :case-try :match-try))
                       (and (>= index 3) (= 1 (% index 2)))
                       :catch (and (>= index 2) (= 0 (% index 2)))
                       _ false)))))

    (fn where-completion? []
      (let [direct-parent (. parents 1)
            outer-parent (. parents 2)]
        (and (fennel.list? direct-parent)
             (rawequal (. direct-parent 1) symbol)
             (pattern-position? outer-parent direct-parent))))

    (fn method-field? [definition ?string-method]
      (or (= :self (tostring (?. definition :metadata :fnl/arglist 1)))
          ?string-method
          (and (fennel.list? definition.definition)
               (or (fennel.sym? (. definition.definition 1) "fn")
                   (fennel.sym? (. definition.definition 1) "λ"))
               (or (and (fennel.table? (. definition.definition 2))
                        (fennel.sym? (. definition.definition 2 1) "self"))
                   (and (fennel.sym? (. definition.definition 2))
                        (fennel.table? (. definition.definition 3))
                        (fennel.sym? (?. definition.definition 3 1) "self"))))))

    (fn starts-with? [prefix str]
      (or (= "" prefix)
          (= prefix (str:sub 1 (length prefix)))))

    (fn typed-prefix []
      "Text of the symbol being edited before the cursor."
      (when symbol
        (case (utils.get-ast-info symbol :bytestart)
          start (when (< start byte)
                  (file.text:sub start (- byte 1))))))

    (fn field-access []
      "When the cursor is completing a multisym field, return its base,
       separator, and the partially typed field name."
      (case (typed-prefix)
        raw (when (and (not= "" raw)
                       (not (raw:match "^[.:]"))
                       (not (raw:match "^%.%.%.?$")))
              (var sep-index nil)
              (for [i (length raw) 1 -1]
                (when (and (not sep-index)
                           (let [char (raw:sub i i)]
                             (or (= "." char) (= ":" char))))
                  (set sep-index i)))
              (when (and sep-index (> sep-index 1))
                (let [base (-> (raw:sub 1 (- sep-index 1))
                               (: :gsub "[.:]+$" ""))
                      separator (raw:sub sep-index sep-index)
                      prefix (raw:sub (+ sep-index 1))]
                  (when (and (not= "" base)
                             (not (base:match "^%."))
                             (not= "?" base))
                    {: base : separator : prefix }))))))

    (fn macro-field-module [base]
      (var found nil)
      (var current scope)
      (while (and current (not found))
        (case (. current.macros base)
          macro-value (when (fennel.table? macro-value)
                        (set found macro-value)))
        (set current current.parent))
      found)

    (fn field-completions [{: base : separator : prefix}]
      (let [macro-module (macro-field-module base)]
        (if (and macro-module (= separator ".") in-call-position?)
            (each [name macro-fn (pairs macro-module)]
              (when (and (= :function (type macro-fn))
                         (utils.valid-sym-field? (tostring name))
                         (starts-with? prefix (tostring name)))
                (add-completion! (.. base "." (tostring name))
                                 {:binding name
                                  :metadata (. METADATA macro-fn)}
                                 :Keyword)))
            (case (analyzer.search-name-and-scope server file base scope)
              definition
              (each [field def ?string-method (navigate.iter-fields server definition)]
                (when (utils.valid-sym-field? field)
                  (let [name (tostring field)]
                    (when (starts-with? prefix name)
                      (if (= ":" separator)
                          (when (method-field? def ?string-method)
                            (add-completion! (.. base ":" name) def))
                          (add-completion! (.. base "." name) def))))))))))

    (fn declared-after-cursor? [definition]
      "A local that is declared later in the same scope is not visible yet."
      (let [binding definition.binding
            bytestart (and (= :table (type binding))
                           (utils.get-ast-info binding :bytestart))]
        (and bytestart (> bytestart byte))))

    (fn position< [a b]
      (or (< a.line b.line)
          (and (= a.line b.line) (< a.character b.character))))

    (fn module-local-name [module]
      (or (module:match "([^.]+)$") module))

    (fn module-required? [module]
      (accumulate [found false _ form (ipairs file.ast) &until found]
        (and (fennel.list? form)
             (fennel.sym? (. form 1))
             (or (= "require" (tostring (. form 1)))
                 (= "include" (tostring (. form 1))))
             (= module (. form 2)))))

    (fn import-insertion-position []
      "Insert before the first top-level form, so leading comments stay on top."
      (case (utils.get-ast-info (. file.ast 1) :bytestart)
        bytestart (utils.byte->position file.text bytestart server.position-encoding)
        _ {:line 0 :character 0}))

    (fn auto-import-completions []
      (when (and server.configuration.auto-import
                 symbol
                 (not file.macro-file?))
        (let [raw (tostring symbol)
              prefix (if (utils.endswith raw "|") (raw:sub 1 -2) raw)
              insertion (import-insertion-position)]
          (when (and (not= "" prefix)
                     (not (prefix:find "[.:]"))
                     (prefix:match "^[%a_]")
                     (position< insertion range.start))
            (let [best {}]
              ;; several patterns can expose the same local name; prefer the
              ;; shortest module name (usually the canonical `require`)
              (each [_ module (ipairs (list-modules server))]
                (let [local-name (module-local-name module)]
                  (when (and (= prefix (local-name:sub 1 (length prefix)))
                             (utils.valid-sym-field? local-name)
                             (not (local-name:find "^%d"))
                             (not (module-required? module))
                             (not (analyzer.search-name-and-scope server file local-name scope)))
                    (let [current (. best local-name)]
                      (when (or (not current)
                                (< (length module) (length current)))
                        (tset best local-name module))))))
              (each [local-name module (pairs best)]
                (let [item (format.completion-item-format server local-name
                                                           {:binding local-name}
                                                           range
                                                           :Module)]
                  (set item.insertText local-name)
                  (set item.textEdit {:newText local-name :range range})
                  (set item.documentation nil)
                  (set item.detail (.. "(require :" module ")"))
                  (set item.additionalTextEdits
                       [{:range {:start insertion :end insertion}
                         :newText (.. "(local " local-name
                                      " (require :" module "))\n")}])
                  (table.insert results item))))))))

    (fn macro-in-scope? [name]
      (var found false)
      (var current scope)
      (while (and current (not found))
        (when (. current.macros (tostring name))
          (set found true))
        (set current current.parent))
      found)

    (fn macro-import-edit [module name]
      "Merge `name` into an existing import-macros map for `module` when that
       import already appears before the cursor; otherwise return nil."
      (let [pattern
            (accumulate [?pattern nil _ form (ipairs file.ast) &until ?pattern]
              (let [start (utils.get-ast-info form :bytestart)]
                (when (and (fennel.list? form)
                           (fennel.sym? (. form 1) :import-macros)
                           (= module (. form 3))
                           start
                           (< start byte)
                           (fennel.table? (. form 2))
                           (not (fennel.sequence? (. form 2))))
                  (. form 2))))]
        (when pattern
          (let [byteend (utils.get-ast-info pattern :byteend)
                bytestart (utils.get-ast-info pattern :bytestart)
                inside (and bytestart byteend
                            (file.text:sub (+ bytestart 1) (- byteend 1)))
                empty? (or (not inside) (not (inside:find "%S")))
                position (utils.byte->position file.text byteend
                                               server.position-encoding)]
            {:range {:start position :end position}
             :newText (if empty? (.. ": " name) (.. " : " name))}))))

    (fn auto-import-macros []
      (when (and server.configuration.auto-import
                 symbol
                 in-call-position?)
        (let [raw (tostring symbol)
              prefix (if (utils.endswith raw "|") (raw:sub 1 -2) raw)
              insertion (import-insertion-position)]
          (when (and (not= "" prefix)
                     (not (prefix:find "[.:]"))
                     (prefix:match "^[%a_]")
                     (position< insertion range.start)
                     (not (macro-in-scope? prefix))
                     (not (analyzer.search-name-and-scope server file prefix scope)))
            (let [best {}]
              ;; a macro exported by several modules is ambiguous: keep the
              ;; canonical (shortest) module, as with module auto-imports
              (each [_ {: name : module} (ipairs (macro-imports.candidates server prefix))]
                (let [current (. best name)]
                  (when (or (not current)
                            (< (length module) (length current)))
                    (tset best name module))))
              (each [name module (pairs best)]
                (let [item (format.completion-item-format server name
                                                           {:binding name}
                                                           range
                                                           :Keyword)]
                  (set item.insertText name)
                  (set item.textEdit {:newText name :range range})
                  (set item.documentation nil)
                  (let [import-line (.. "(import-macros {: " name "} :" module ")")
                        edit (macro-import-edit module name)]
                    (set item.detail import-line)
                    (set item.additionalTextEdits
                         [(or edit
                              {:range {:start insertion :end insertion}
                               :newText (.. import-line "\n")})]))
                  ;; resolve the macro's docs from the module that will be imported
                  (set item.data {:uri file.uri
                                  :byte byte
                                  :module-name module
                                  :field name})
                  (table.insert results item))))))))

    (fn expression-completions []
      (local seen-manglings {})
      (each [_ global* (ipairs file.allowed-globals)]
        (when (not (. seen-manglings global*))
          (set (. seen-manglings global*) true)
          (case (analyzer.search-name-and-scope server file global* scope)
            def (add-completion! global* def)
            _ (do
                (when (not file.macro-file?)
                  (io.stderr:write "BAD!!!! undocumented global: " (tostring global*) "\n"))
                (add-completion! global* {})))))

      (each [k v (pairs docs.literals)]
        (add-completion! k v))

      (var scope scope)
      (while scope
        (each [mangling (pairs scope.manglings)]
          (when (not (. seen-manglings mangling))
            (set (. seen-manglings mangling) true)
            (case (analyzer.search-name-and-scope server file mangling scope)
              def (when (not (declared-after-cursor? def))
                    (add-completion! mangling def))
              _ (add-completion! mangling {}))))

        (when in-call-position?
          (each [macro* macro-value (pairs scope.macros)]
            (add-completion! macro*
                             {:binding macro*
                              :metadata (. METADATA macro-value)}
                             :Keyword))

          (each [special (pairs scope.specials)]
             (case (analyzer.search-name-and-scope server file special scope)
               def (add-completion! special def :Operator)
               _ (do
                   (io.stderr:write "BAD!!!! undocumented special: " (tostring special) "\n")
                   {:label special}))))
        (set scope scope.parent))
      (when (where-completion?)
        (case (docs.get-builtin server :where)
          document (add-completion! "where" document :Keyword)))
      (auto-import-completions)
      (auto-import-macros))

    (fn binding-completions []
      "completions when you're writing a destructure pattern. We suggest identifiers which are unknown"
      (let [seen {}]
        (each [_ {: message} (ipairs file.compile-errors)]
          (case (message:match "unknown identifier: ([a-zA-Z0-9_-]+)")
            (where identifier (not (. seen identifier)))
            (do (tset seen identifier true)
                (add-completion! identifier {} :Variable))))))

    (fn destructure-source []
      "When the cursor sits in the key position of a map destructuring pattern,
       as in `(local {: |} (require :mod))`, return the ast of the value being
       destructured so its fields can be completed. `import-macros` names a
       module instead of evaluating a value, so it returns `{: module-name}`."
      (let [pattern (. parents 1)
            container (. parents 2)
            enclosing (. parents 3)
            ;; `[...]` binds positionally, so it has no keys to complete
            map-pattern? (and (fennel.table? pattern)
                              (not (fennel.sequence? pattern)))
            ;; the `|` cursor marker gets compiled as a symbol of its own
            marker? (= "|" (tostring symbol))
            ;; a symbol in value position is a binding, not a key
            binding-position? (and map-pattern?
                                   (not marker?)
                                   (accumulate [?found false _ v (pairs pattern) &until ?found]
                                     (rawequal v symbol)))]
        (when (and map-pattern? (not binding-position?))
          (if (and (fennel.list? container)
                   (= :local (tostring (. container 1)))
                   (rawequal pattern (. container 2)))
              (. container 3)
              (and (fennel.table? container)
                   (fennel.list? enclosing)
                   (= :let (tostring (. enclosing 1))))
              (accumulate [source nil i child (ipairs container) &until source]
                (when (and (rawequal child pattern) (= 1 (% i 2)))
                  (. container (+ i 1))))
              ;; `(import-macros {: |} :mod)` names a module, and macro modules
              ;; live on the macro path instead of being evaluated as a value
              (and (fennel.list? container)
                   (= :import-macros (tostring (. container 1)))
                   (rawequal pattern (. container 2))
                   (= :string (type (. container 3))))
              {:module-name (. container 3)}))))

    (fn destructure-definition [source]
      "Resolve the destructured value to a definition whose fields can be listed."
      (if (and (= :table (type source)) source.module-name)
          (module-definition server source.module-name)
          (analyzer.search server file source {} {})))

    (fn destructure-key-completions [source]
      "Complete the exported fields of `source` as destructuring keys. The
       completion inserts the `:key key` shorthand pair, because a bare `:key`
       is not a valid pattern."
      (case (destructure-definition source)
        definition
        (do
          ;; replace any partially typed key, including its leading colon
          (var start byte)
          (while (and (> start 1)
                      (: (file.text:sub (- start 1) (- start 1)) :match "^[%w%-_%.]$"))
            (set start (- start 1)))
          ;; `{: |` and `{:|` are both common: eat the space before the colon
          (var look (- start 1))
          (while (and (> look 0) (: (file.text:sub look look) :match "^%s$"))
            (set look (- look 1)))
          (when (and (> look 0) (= ":" (file.text:sub look look)))
            (set start look))
          (let [edit-range {:start (utils.byte->position file.text start server.position-encoding)
                            :end position}]
            (each [field def (navigate.iter-fields server definition)]
              (when (utils.valid-sym-field? field)
                (let [name (tostring field)
                      insert (.. ":" name " " name)
                      item (format.completion-item-format server name def edit-range :Field)]
                  (set item.insertText insert)
                  ;; the shared itemDefaults.editRange can't describe this
                  ;; edit: it starts before the partially typed key
                  (set item.textEdit {:newText insert :range edit-range})
                  ;; keep enough context for completionItem/resolve: the macro
                  ;; module isn't imported yet, so the label alone can't resolve
                  (when (?. source :module-name)
                    (set item.data {:uri file.uri
                                    :byte byte
                                    :module-name source.module-name
                                    :field name}))
                  (table.insert results item))))))
        _ nil))

    (fn string-start-before-cursor []
      "Byte index of the `:` or `\"` that opens the string containing the
       cursor, or nil when the cursor is not in such a string."
      (var start (- byte 1))
      (while (and (> start 0)
                  (not (: (file.text:sub start start) :match "[%s%(%)%[%]{}]")))
        (set start (- start 1)))
      (set start (+ start 1))
      (let [first-char (file.text:sub start start)]
        (when (or (= ":" first-char) (= "\"" first-char))
          start)))

    (fn string-field-target []
      "When the cursor is in the field string of `(. object :field)` or
       `(: object :field)`, return the object and the edit range."
      (let [call (accumulate [?call nil _ parent (ipairs parents) &until ?call]
                   (if (and (fennel.list? parent)
                            (fennel.sym? (. parent 1))
                            (or (= "." (tostring (. parent 1)))
                                (= ":" (tostring (. parent 1)))))
                     parent))]
        (when (and call (>= (length call) 3))
          (case (string-start-before-cursor)
            start
            (let [first-char (file.text:sub start start)
                  prefix (if (= ":" first-char) ":"
                             (= "\"" first-char) "\"")]
              {:object (. call 2)
               :range {:start (utils.byte->position file.text start server.position-encoding)
                       :end position}
               :prefix prefix})))))

    (fn require-target []
      "When the cursor is in the module string of `(require :module)`, return
       the edit range and the string prefix."
      (let [call (accumulate [?call nil _ parent (ipairs parents) &until ?call]
                   (if (and (fennel.list? parent)
                            (fennel.sym? (. parent 1))
                            (= "require" (tostring (. parent 1))))
                     parent))]
        (when (and call (= 2 (length call)))
          (case (string-start-before-cursor)
            start
            (let [first-char (file.text:sub start start)
                  prefix (if (= ":" first-char) ":"
                             (= "\"" first-char) "\"")]
              {: prefix
               :module-prefix (file.text:sub (+ start 1) (- byte 1))
               :range {:start (utils.byte->position file.text start server.position-encoding)
                       :end position}})))))

    (fn module-completions [{: module-prefix : prefix : range}]
      (let [base (module-parent module-prefix)]
        (each [_ entry (ipairs (list-module-entries server))]
          (when (module-direct-child? base entry.module)
            (let [insert (.. prefix entry.module)
                  item (format.completion-item-format server entry.module {} range
                                                       entry.kind)]
              (set item.insertText insert)
              (set item.textEdit {:newText insert : range})
              (set item.data {: uri
                              : byte
                              :module-uri entry.uri
                              :module-kind entry.kind
                              :language entry.language})
              (when (not server.client-capable-of-good-completions?)
                (set item.documentation
                     (module-documentation server entry.uri entry.kind entry.language)))
              (table.insert results item))))))

    (fn string-field-completions [{: object : range : prefix}]
      (case (analyzer.search server file object {} {})
        definition
        (each [field def (navigate.iter-fields server definition)]
          (when (utils.valid-sym-field? field)
            (let [name (tostring field)
                  insert (.. prefix name)
                  item (format.completion-item-format server name def range :Field)]
              (set item.insertText insert)
              (set item.textEdit {:newText insert :range range})
              (table.insert results item))))))

    (let [field (field-access)]
      (case (require-target)
        target (module-completions target)
        _ (case (string-field-target)
            target (string-field-completions target)
            _ (case (destructure-source)
                source (destructure-key-completions source)
                _ (if (and field (not (. file.definitions symbol)))
                      (field-completions field)
                      (when symbol
                        (if (. file.definitions symbol)
                            (binding-completions)
                            (expression-completions))))))))

    (if server.client-capable-of-good-completions?
      {:itemDefaults {:editRange (if server.client-capable-of-insert-replace-completions?
                                     {:insert {:start range.start :end position}
                                      :replace range}
                                     range)
                      :data {: uri : byte}}
       :items results
       :isIncomplete false}
      results)))

(fn completionItem/resolve [server _send completion-item]
  (let [{: uri
         : byte
         : module-name
         : field
         : module-uri
         : module-kind
         : language} completion-item.data
        file (or (files.get-by-uri server uri) {})]
    (if module-uri
        (set completion-item.documentation
             (module-documentation server module-uri module-kind language))
        module-name
        ;; a macro key completed in an `import-macros` pattern: the import
        ;; doesn't exist yet, so resolve the field from the module itself
        (case (module-definition server module-name field)
          definition
          (set completion-item.documentation
               (format.hover-format server field definition)))
        (let [(_symbol parents) (analyzer.find-symbol server file byte)
              scope (or (. file.scopes _symbol)
                        (accumulate [?find nil _ parent (ipairs parents) &until ?find]
                          (. file.scopes parent))
                        file.scope)
              result (analyzer.search-name-and-scope server file completion-item.label scope)]
          (when result
            (set completion-item.documentation
                 (format.hover-format server completion-item.label result)))))
    completion-item))

{: textDocument/completion
 : completionItem/resolve}
