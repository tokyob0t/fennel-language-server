"Handlers
You finally made it. Here is the main code that implements the language server protocol

Every time the client sends a message, it gets handled by a function in the corresponding table type.
(ie, a textDocument/didChange notification will call notifications.textDocument/didChange
 and a textDocument/defintion request will call requests.textDocument/definition)"

(local lint      (require :fennel-ls.lint))
(local message   (require :fennel-ls.message))
(local files     (require :fennel-ls.files))
(local config    (require :fennel-ls.config))
(local index     (require :fennel-ls.index))
(local analyzer  (require :fennel-ls.analyzer))
(local macro-imports (require :fennel-ls.macro-imports))
(local formatter (require :fennel-ls.formatter))
(local colors    (require :fennel-ls.color))
(local formatting (require :fennel-ls.formatting))
(local inlay-hints (require :fennel-ls.inlay-hints))
(local compiler (require :fennel-ls.compiler))
(local source-positions (require :fennel-ls.source-positions))
(local utils     (require :fennel-ls.utils))
(local fennel    (require :fennel))

(local requests [])
(local notifications [])

(λ requests.initialize [server _send params]
  (config.initialize server params)
  (let [capabilities
        {:positionEncoding server.position-encoding
         :textDocumentSync {:openClose true
                            :change 2
                            :save true}
         ;; :notebookDocumentSync nil
         :completionProvider {:workDoneProgress false
                              :resolveProvider server.client-capable-of-good-completions?
                              :triggerCharacters ["(" "[" "{"
                                                  ;; The LSP spec claims that "characters that make up identifiers don't need to be listed here"
                                                  ;; > https://github.com/microsoft/language-server-protocol/blob/4a4ff53db00d8c5e57630ff364dedf1918cbb612/_specifications/lsp/3.18/language/completion.md?plain=1#L205
                                                  ;; but many editors don't consider these to be identifier characters, even though they are
                                                  "." ":" "!" "^" "$" "%" "&" "*" "+" "/" "<" "=" ">" "?"]
                              :completionItem {:labelDetailsSupport false}}
         :hoverProvider {:workDoneProgress false}
         :signatureHelpProvider {:workDoneProgress false
                                 :triggerCharacters [" "]
                                 :retriggerCharacters [" "]}
         ;; :declarationProvider nil
         :definitionProvider {:workDoneProgress false}
         ;; :typeDefinitionProvider nil
         ;; :implementationProvider nil
         :referencesProvider {:workDoneProgress false}
         :documentHighlightProvider {:workDoneProgress false}
         :documentSymbolProvider {:workDoneProgress false}
         :codeActionProvider {:workDoneProgress false}
         ;; :codeLensProvider nil
         :documentLinkProvider {:workDoneProgress false
                                :resolveProvider false}
         :colorProvider {:workDoneProgress false}
         :documentFormattingProvider (when server.configuration.fnlfmt
                                       {:workDoneProgress false})
         ;; :documentRangeFormattingProvider nil
         ;; :documentOnTypeFormattingProvider nil
         :renameProvider {:workDoneProgress false
                          :prepareProvider true}
         ;; :foldingRangeProvider nil
         ;; :executeCommandProvider nil
         ;; :selectionRangeProvider nil
         ;; :linkedEditingRangeProvider nil
         ;; :callHierarchyProvider nil
         ;; :semanticTokensProvider nil
         ;; :monikerProvider nil
         ;; :typeHierarchyProvider nil
         ;; :inlineValueProvider nil
         ;; :inlayHintProvider nil
         :inlayHintProvider {:workDoneProgress false}
         :diagnosticProvider {:workDoneProgress false
                              :interFileDependencies true
                              :workspaceDiagnostics true}
         :workspaceSymbolProvider {:workDoneProgress false}
         :workspace {:fileOperations {:didRename {:filters [{:pattern {:glob "**/*.fnl"}}
                                                           {:pattern {:glob "**/*.fnlm"}}
                                                           {:pattern {:glob "**/*.lua"}}
                                                           {:pattern {:glob "**/.flsproject.json"}}]}}}}]
         ;; :workspace {:workspaceFolders nil
         ;;             :fileOperations {:didCreate nil
         ;;                              :willCreate nil
         ;;                              :didRename nil
         ;;                              :willRename nil
         ;;                              :didDelete nil
         ;;                              :willDelete nil}}
         ;; :experimental nil)
    {: capabilities
     :serverInfo {:name "fennel-ls" :version utils.version}}))

(λ requests.workspace/symbol [server _send params]
  (index.workspace-symbols server (?. params :query)))

(λ requests.textDocument/definition [server _send {: position :textDocument {: uri}}]
  (let [file (files.get-by-uri server uri)
        byte (utils.position->byte file.text position server.position-encoding)]
    (case-try (analyzer.find-symbol server file byte)
      (symbol [parent])
      (let [search-target (if (. file.require-calls parent) parent symbol)]
        (analyzer.search server file search-target {:stop-early? true} {: byte}))
      result
      (if result.file
        (message.range-and-uri server result.file (or result.binding result.definition)))
      (catch _ nil))))

;; DocumentHighlightKind
(local documentHighlightKind {:Text 1 :Read 2 :Write 3})

(λ requests.textDocument/documentHighlight [server _send {: position
                                                          :textDocument {: uri}}]
  (let [this-file (files.get-by-uri server uri)
        byte (utils.position->byte this-file.text position server.position-encoding)]
    (match-try (analyzer.find-symbol server this-file byte)
      symbol
      (analyzer.find-nearest-definition server this-file symbol byte)
      {: referenced-by :file {:uri this-file.uri &as file} : binding}
      (let [result (icollect [_ {:symbol reference} (ipairs referenced-by)]
                     {:range (message.ast->range server file reference)
                      :kind documentHighlightKind.Read})]
        (table.insert result {:range (message.ast->range server file binding)
                              :kind documentHighlightKind.Write})
        result)
      (catch _ nil))))

(λ requests.textDocument/references [server _send {: position
                                                   :textDocument {: uri}
                                                   :context {:includeDeclaration
                                                             include-declaration?}}]
  (let [file (files.get-by-uri server uri)
        byte (utils.position->byte file.text position server.position-encoding)
        result []
        seen {}]
    (fn add-location [{:file other :symbol reference}]
      (case (message.range-and-uri server other reference)
        location (let [range location.range
                       key (.. other.uri ":"
                                range.start.line ":" range.start.character ":"
                                range.end.line ":" range.end.character)]
                   (when (not (. seen key))
                     (tset seen key true)
                     (table.insert result location)))))
    (case (analyzer.find-symbol server file byte)
      symbol
      (let [{: declarations : references} (index.references server file symbol byte)]
        (each [_ reference (ipairs references)]
          (add-location reference))
        (when include-declaration?
          (each [_ declaration (ipairs declarations)]
            (add-location declaration)))
        result))))

(λ requests.textDocument/signatureHelp [server
                                        _send
                                        {:textDocument {: uri} : position}]
  (let [file (files.get-by-uri server uri)
        byte (utils.position->byte file.text position server.position-encoding)]
    (case-try (analyzer.find-nearest-call server file byte)
      (call active-parameter)
      (analyzer.find-definition server file call)
      {:indeterminate nil &as definition}
      (formatter.signature-help-format definition)
      signature
      (message.call->signature-help server file call
                                      signature
                                      active-parameter)
      (catch _ nil))))

(λ requests.textDocument/hover [server _send {: position :textDocument {: uri}}]
  (let [file (files.get-by-uri server uri)
        byte (utils.position->byte file.text position server.position-encoding)]
    (or
      (case-try (analyzer.find-symbol server file byte)
        (symbol parents) (analyzer.search server file symbol {} {: byte})
        {:indeterminate nil &as result}
        (let [opts {:macroexpansion (case-try parents
                                              (where [[(= symbol) &as parent]])
                                              file.macro-calls
                                              {parent expansion}
                                              (fennel.view expansion)
                                              (catch _ nil))}]
          {:contents (formatter.hover-format server (tostring symbol) result opts)
           :range (message.ast->range server file symbol)})
        (catch _ nil))
      (case (analyzer.find-table server file byte)
        table-ast
        {:contents (formatter.hover-format server "" {:definition table-ast :file file})
         :range (message.ast->range server file table-ast)}))))

(λ requests.textDocument/documentSymbol [server _send {:textDocument {: uri}}]
  (let [file (files.get-by-uri server uri)
        symbols (analyzer.find-document-symbols server file)]
    (message.document-symbol-format server file symbols)))

(λ requests.textDocument/documentLink [server _send {:textDocument {: uri}}]
  (let [file (files.get-by-uri server uri)
        links []]
    (compiler.compile server file)
    (each [call _ (pairs file.require-calls)]
      (let [module (. call 2)]
        (when (= :string (type module))
          (case (files.get-by-module server module file.macro-file?)
            target
            (let [span (. (source-positions.argument-spans file call) 1)]
              (when span
                (table.insert links
                  {:range
                   {:start (utils.byte->position file.text span.start
                                                 server.position-encoding)
                    :end (utils.byte->position file.text (+ span.end 1)
                                               server.position-encoding)}
                   :target target.uri
                   :tooltip (.. "Open module " module)})))))))
    links))

(λ requests.textDocument/documentColor [server _send {:textDocument {: uri}}]
  (let [file (files.get-by-uri server uri)]
    (colors.document-color server file)))

(λ requests.textDocument/colorPresentation [server _send {:textDocument {: uri} :range range :color color}]
  (let [file (files.get-by-uri server uri)]
    (colors.color-presentations server file range color)))

(λ requests.textDocument/formatting [server _send {:textDocument {: uri}}]
  (let [file (files.get-by-uri server uri)]
    (formatting.format server file)))

(λ requests.textDocument/inlayHint [server _send {:textDocument {: uri} :range range}]
  (let [file (files.get-by-uri server uri)]
    (inlay-hints.inlay-hints server file range)))

(set {:textDocument/completion requests.textDocument/completion
      :completionItem/resolve requests.completionItem/resolve}
     (require :fennel-ls.completion))

(fn symbol-parts [symbol]
  (utils.multi-sym-split (tostring symbol)))

(fn rename-segment [symbol target-name field?]
  "The 1-based segment of `symbol` to replace, or nil when it does not name
   the target."
  (let [parts (symbol-parts symbol)
        n (length parts)]
    (if field?
        (when (= target-name (. parts n)) n)
        (when (= target-name (. parts 1)) 1))))

(fn rename-changes [server new-name target-name field? entries]
  (let [changes {}
        seen {}]
    (each [_ {:file other :symbol symbol} (ipairs entries)]
      (case (rename-segment symbol target-name field?)
        segment
        (case (message.multisym->range server other symbol segment)
          range
          (let [uri other.uri
                key (.. uri ":"
                         range.start.line ":" range.start.character ":"
                         range.end.line ":" range.end.character)
                edits (or (. changes uri) [])]
            (when (not (. seen key))
              (tset seen key true)
              (table.insert edits {:range range :newText new-name})
              (tset changes uri edits))))))
    (each [_ edits (pairs changes)]
      (table.sort edits
        (fn [a b]
          (or (> a.range.start.line b.range.start.line)
              (and (= a.range.start.line b.range.start.line)
                   (> a.range.start.character b.range.start.character))))))
    changes))

(λ requests.textDocument/rename [server _send {: position :textDocument {: uri} :newName new-name}]
  (let [file (files.get-by-uri server uri)
        byte (utils.position->byte file.text position server.position-encoding)]
    (case (analyzer.find-symbol server file byte)
      symbol
      (let [target (analyzer.find-nearest-definition server file symbol byte)
            binding (?. target :binding)
            target-file (?. target :file)]
        (when (and binding target-file)
          (let [target-parts (symbol-parts binding)
                field? (> (length target-parts) 1)
                target-name (. target-parts (length target-parts))
                {: declarations : references} (index.references server file symbol byte)
                entries (icollect [_ reference (ipairs references) &into declarations]
                          reference)
                changes (rename-changes server new-name target-name field? entries)]
            (when (next changes)
              {:changes changes}))))
      _ nil)))

(λ requests.textDocument/prepareRename [server send_ {: position :textDocument {: uri}}]
  (let [file (files.get-by-uri server uri)
        byte (utils.position->byte file.text position server.position-encoding)]
    (case (analyzer.find-symbol server file byte)
      symbol
      (let [target (analyzer.find-nearest-definition server file symbol byte)
            binding (?. target :binding)
            target-file (?. target :file)]
        (when (and binding target-file)
          (let [target-parts (symbol-parts binding)
                field? (> (length target-parts) 1)
                target-name (. target-parts (length target-parts))]
            (case (rename-segment symbol target-name field?)
              segment (message.multisym->range server file symbol segment)
              _ nil))))
      _ nil)))

(fn pos<= [pos-1 pos-2]
  (or (< pos-1.line pos-2.line)
      (and (= pos-1.line pos-2.line)
           (<= pos-1.character pos-2.character))))

(fn overlap? [range-1 range-2]
  (and (pos<= range-1.start range-2.end)
       (pos<= range-2.start range-1.end)))

(λ requests.textDocument/codeAction [server _send {: range :textDocument {: uri}}]
  (let [file (files.get-by-uri server uri)
        byte (utils.position->byte file.text range.start server.position-encoding)
        results []]
    (lint.add-lint-diagnostics server file)
    (case-try (analyzer.find-symbol server file byte)
      (symbol_ [[symbol_ &as parent]]) file.macro-calls
      {parent expansion} (table.insert results
                           {:title "Expand macro"
                            :edit {:changes {uri [{:range (message.ast->range server file parent)
                                                   :newText (fennel.view expansion)}]}}}))
    (icollect [_ diagnostic (ipairs file.diagnostics) &into results]
      (if (overlap? diagnostic.range range)
        (message.diagnostic->code-action server file diagnostic :quickfix)))))

(λ requests.textDocument/diagnostic [server _send {:textDocument {: uri}}]
  (let [file (files.get-by-uri server uri)]
    (lint.add-lint-diagnostics server file)
    {:kind "full"
     :items file.diagnostics}))

(λ requests.workspace/diagnostic [server _send _params]
  (let [items []]
    (each [_ file (ipairs (index.all-files server))]
      (set file.diagnostics nil)
      (lint.add-lint-diagnostics server file)
      (table.insert items
        {:kind "full"
         :uri file.uri
         :items file.diagnostics}))
    {:items items}))

(fn push-diagnostics [server file]
  (when (not server.client-capable-of-pull-diagnostics?)
    (tset server.files-pending-lint file.uri true)))

(λ notifications.textDocument/didChange [server _send {: contentChanges :textDocument {: uri}}]
  (let [file (files.get-by-uri server uri)
        file (files.set-uri-contents server uri (utils.apply-changes file.text contentChanges server.position-encoding))]
    (index.invalidate-uri! server uri)
    (when (macro-imports.macro-file? file)
      (macro-imports.invalidate-uri! server uri))
    (push-diagnostics server file)))

(λ notifications.textDocument/didOpen [server _send {:textDocument {: text : uri}}]
  (local file (files.set-uri-contents server uri text))
  (index.invalidate-uri! server uri)
  (push-diagnostics server file)
  (set file.open? true))

(λ notifications.textDocument/didSave [server _send {:textDocument {: uri}}]
  (set server.module-list nil)
  (set server.module-list-key nil)
  (index.invalidate-uri! server uri)
  (let [file (files.get-by-uri server uri)]
    (when (or (and file (macro-imports.macro-file? file))
              (config.config-file? uri))
      (macro-imports.invalidate! server)))
  (when (config.config-file? uri)
    (config.reload server))
  ;; TODO recompute for files when macro is changed
  (each [k (pairs fennel.macro-loaded)] (tset fennel.macro-loaded k nil)))

(λ notifications.textDocument/didClose [server _send {:textDocument {: uri}}]
  (local file (files.get-by-uri server uri))
  (set file.open? false)
  (each [k (pairs fennel.macro-loaded)] (tset fennel.macro-loaded k nil))
  ;; TODO only reload from disk if we didn't get a didSave, instead of always
  (files.flush-uri server uri)
  (index.invalidate-uri! server uri)
  (tset server.files-pending-lint uri nil))

(λ notifications.initialized [server send _params]
  (when (and server.root-uri
             (?. server.client-capabilities
                 :workspace :didChangeWatchedFiles :dynamicRegistration))
    (let [id server.next-request-id]
      (set server.next-request-id (+ id 1))
      (send
        (message.create-request
          id :client/registerCapability
          {:registrations
           [{:id "fennel-ls-watched-files"
             :method "workspace/didChangeWatchedFiles"
             :registerOptions
             {:watchers [{:globPattern "**/*.fnl"}
                         {:globPattern "**/*.fnlm"}
                         {:globPattern "**/*.lua"}
                         {:globPattern "**/.flsproject.json"}
                         {:globPattern "**/.fennel-ls/docsets/**"}]}}]})))))

(λ notifications.workspace/didChangeWatchedFiles [server _send {:changes changes}]
  (var config-changed? false)
  (each [_ {: uri :type _change-type} (ipairs changes)]
    (index.invalidate-uri! server uri)
    (when (not (?. server.files uri :open?))
      (files.flush-uri server uri))
    (when (or (config.config-file? uri)
              (string.find uri ".fennel-ls/docsets/" 1 true))
      (set config-changed? true)))
  (set server.module-list nil)
  (set server.module-list-key nil)
  (when config-changed?
    (config.reload server)))

(λ notifications.workspace/didRenameFiles [server _send {:files renamed}]
  (each [_ {: oldUri : newUri} (ipairs renamed)]
    (files.flush-uri server oldUri)
    (files.flush-uri server newUri)
    (index.invalidate-uri! server oldUri)
    (index.invalidate-uri! server newUri)
    (when (or (config.config-file? oldUri)
              (config.config-file? newUri))
      (config.reload server)))
  (set server.modules nil)
  (set server.macro-modules nil)
  (set server.module-list nil)
  (set server.module-list-key nil))

(λ requests.shutdown [_server _send]
  "The server still needs to respond to this request, so the program can't close yet. Just wait until notifications.exit"
  nil)

(λ notifications.exit [_server]
  "This is the real shutdown request, we can quit now"
  (os.exit 0))

{: requests
 : notifications}
