(local faith (require :faith))
(local fennel (require :fennel))

(set debug.getinfo (or fennel.getinfo debug.getinfo))
(set debug.traceback (or fennel.traceback debug.traceback))

(case (string.match (or (os.getenv "FAITH_TEST") "")
                    "([^ ]+) ?([^ ]*)")
  (module "") (faith.run [module])
  (module function) (do
                      (tset package.loaded module
                            {function (. (require module) function)})
                      (faith.run [module]))
  _ (faith.run
      [:test.json-rpc
       :test.dispatch
       :test.string-processing
       :test.uri
       :test.capabilities
       :test.analyzer
       :test.color
       :test.formatting
       :test.docsets
       :test.inlay-hints
       :test.macro-imports
       :test.settings
       :test.diagnostic
       :test.goto-definition
       :test.hover
       :test.completion
       :test.references
       :test.document-highlight
       :test.document-symbol
       :test.workspace-symbol
       :test.workspace-watch
       :test.workspace-rename
       :test.document-link
       :test.workspace-diagnostic
       :test.signature-help
       :test.lint
       :test.code-action
       :test.rename
       :test.misc
       :test.cli
       :test.config-schema
       :test.meta]))
