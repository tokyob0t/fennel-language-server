(local fennel-ls (require :fennel-ls.cli))
(local message (require :fennel-ls.message))

(local ROOT-PATH "/path/to/test/project")

(local ROOT-URI
  (.. "file://" ROOT-PATH))

(local default-encoding :utf-8)

(fn next-id! [self]
  (set self.prev-id (+ self.prev-id 1))
  self.prev-id)

(fn open-file! [self name text]
  (fennel-ls.handle-one-message self.server
    (message.create-notification :textDocument/didOpen
      {:textDocument
       {:uri name
        :languageId "fennel"
        :version 1
        : text}})))

(fn pretend-this-file-exists! [self name text]
  (tset self.server.preload name text))

(fn change-text! [self name contentChanges]
  (fennel-ls.handle-one-message self.server
    (message.create-notification :textDocument/didChange
      {: contentChanges
       :textDocument
       {:uri name
        :languageId "fennel"
        :version 2}})))

(fn completion [self file position]
  (fennel-ls.handle-one-message self.server
    (message.create-request (next-id! self) :textDocument/completion
     {: position
      :textDocument {:uri file}})))

(fn completion-item-resolve [self completion-item]
  (fennel-ls.handle-one-message self.server
    (message.create-request (next-id! self) :completionItem/resolve
     completion-item)))

(fn initialized [self]
  (fennel-ls.handle-one-message self.server
    (message.create-notification :initialized {})))

(fn workspace-symbol [self query]
  (fennel-ls.handle-one-message self.server
    (message.create-request (next-id! self) :workspace/symbol
      {:query query})))

(fn definition [self file position]
  (fennel-ls.handle-one-message self.server
    (message.create-request (next-id! self) :textDocument/definition
      {: position
       :textDocument {:uri file}})))

(fn hover [self file position]
  (fennel-ls.handle-one-message self.server
     (message.create-request (next-id! self) :textDocument/hover
       {: position
        :textDocument {:uri file}})))

(fn references [self file position ?includeDeclaration]
  (fennel-ls.handle-one-message self.server
    (message.create-request (next-id! self) :textDocument/references
     {: position
      :textDocument {:uri file}
      :context {:includeDeclaration (not (not ?includeDeclaration))}})))

(fn document-highlight [self file position]
  (fennel-ls.handle-one-message self.server
    (message.create-request (next-id! self) :textDocument/documentHighlight
     {: position
      :textDocument {:uri file}})))

(fn document-symbol [self file]
  (fennel-ls.handle-one-message self.server
    (message.create-request (next-id! self) :textDocument/documentSymbol
     {:textDocument {:uri file}})))

(fn document-color [self file]
  (fennel-ls.handle-one-message self.server
    (message.create-request (next-id! self) :textDocument/documentColor
     {:textDocument {:uri file}})))

(fn color-presentation [self file range color]
  (fennel-ls.handle-one-message self.server
    (message.create-request (next-id! self) :textDocument/colorPresentation
     {: range
      : color
      :textDocument {:uri file}})))

(fn formatting [self file]
  (fennel-ls.handle-one-message self.server
    (message.create-request (next-id! self) :textDocument/formatting
     {:textDocument {:uri file}
      :options {:tabSize 2 :insertSpaces true}})))

(fn document-link [self file]
  (fennel-ls.handle-one-message self.server
    (message.create-request (next-id! self) :textDocument/documentLink
      {:textDocument {:uri file}})))

(fn inlay-hint [self file range]
  (fennel-ls.handle-one-message self.server
    (message.create-request (next-id! self) :textDocument/inlayHint
     {: range
      :textDocument {:uri file}})))

(fn signature-help [self file position]
  (fennel-ls.handle-one-message
    self.server
    (message.create-request (next-id! self)
                            :textDocument/signatureHelp
                            {: position
                             :textDocument {:uri file}})))

(fn rename [self file position newName]
  (fennel-ls.handle-one-message self.server
    (message.create-request (next-id! self) :textDocument/rename
     {: position
      :textDocument {:uri file}
      : newName})))

(fn prepare-rename [self file position]
  (fennel-ls.handle-one-message self.server
    (message.create-request (next-id! self) :textDocument/prepareRename
     {: position
      :textDocument {:uri file}})))

(fn workspace-diagnostic [self]
  (fennel-ls.handle-one-message self.server
    (message.create-request (next-id! self) :workspace/diagnostic
      {:previousResultIds []})))

(fn diagnostic [self file ?previousResultId]
  (fennel-ls.handle-one-message self.server
    (message.create-request (next-id! self) :textDocument/diagnostic
     (let [params {:textDocument {:uri file}}]
       (when ?previousResultId
         (set params.previousResultId ?previousResultId))
       params))))

(fn code-action [self file range]
  (fennel-ls.handle-one-message self.server
    (message.create-request (next-id! self) :textDocument/codeAction
     {: range
      :textDocument {:uri file}
      :context {:diagnostics []}})))

(fn did-rename-files [self files]
  (fennel-ls.handle-one-message self.server
    (message.create-notification :workspace/didRenameFiles
      {:files files})))

(fn did-save [self file]
  (fennel-ls.handle-one-message self.server
    (message.create-notification :textDocument/didSave
     {:textDocument {:uri file}})))


(local client-mt
  {:__index {: open-file!
             : change-text!
             : pretend-this-file-exists!
             : completion
             : completion-item-resolve
             : initialized
             : workspace-symbol
             : definition
             : hover
             : references
             : document-highlight
             : document-symbol
             : document-color
             : color-presentation
             : formatting
             : document-link
             : inlay-hint
             : signature-help
             : rename
             : prepare-rename
             : code-action
             : diagnostic
             : workspace-diagnostic
             : did-rename-files
             : did-save}})

{: client-mt
 : default-encoding
 : ROOT-URI
 : ROOT-PATH}
