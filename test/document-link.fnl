(local faith (require :faith))
(local {: view} (require :fennel))
(local {: create-client} (require :test.utils))
(local {: ROOT-URI} (require :test.utils.client))

(fn test-require-link []
  (let [{: client : uri} (create-client
                           {:foo.fnl "(fn target [] nil)\n{: target}"
                            :main.fnl "(local foo (require :foo))\n(foo.target)"})
        [{: result}] (client:document-link uri)]
    (faith.= 1 (length result) (view result))
    (faith.= (.. ROOT-URI "/foo.fnl") (. result 1 :target))
    (faith.= "Open module foo" (. result 1 :tooltip))
    (faith.= {:line 0 :character 20} (. result 1 :range :start))
    (faith.= {:line 0 :character 24} (. result 1 :range :end)))
  nil)

(fn test-missing-module []
  (let [{: client : uri} (create-client "(local foo (require :missing))")
        [{: result}] (client:document-link uri)]
    (faith.= [] result))
  nil)

(fn test-lua-module-link []
  (let [{: client : uri} (create-client
                           {:foo.lua "return {}\n"
                            :main.fnl "(local foo (require :foo))\n(foo.bar)"}
                           nil
                           {:package-path "./?.lua"})
        [{: result}] (client:document-link uri)]
    (faith.= 1 (length result) (view result))
    (faith.= (.. ROOT-URI "/foo.lua") (. result 1 :target))
    (faith.= "Open module foo" (. result 1 :tooltip)))
  nil)

{: test-require-link
 : test-missing-module
 : test-lua-module-link}
