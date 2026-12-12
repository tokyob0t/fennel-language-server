(local faith (require :faith))
(local {: create-client} (require :test.utils))
(local {: ROOT-URI} (require :test.utils.client))

(fn test-did-rename-files []
  (let [{: client : server} (create-client
                                    {:foo.fnl "(local M {})\n(fn M.target [] nil)\nM"
                                     :main.fnl "(local foo (require :foo))\n(foo.target)"})]
    (client:workspace-symbol "")
    (faith.= false server.index.dirty?)
    (client:did-rename-files
      [{:oldUri (.. ROOT-URI "/foo.fnl")
        :newUri (.. ROOT-URI "/bar.fnl")}])
    (faith.= true server.index.dirty?)
    (faith.= nil server.modules))
  nil)

{: test-did-rename-files}
