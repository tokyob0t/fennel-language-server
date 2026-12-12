(local faith (require :faith))
(local {: view} (require :fennel))
(local {: create-client} (require :test.utils))

(fn names [symbols]
  (icollect [_ {: name} (ipairs symbols)] name))

(fn check-names [expected symbols ?context]
  (faith.= expected (names symbols)
           (.. (or ?context "") "\n" (view symbols))))

(fn test-workspace-symbol []
  (let [{: client} (create-client
                           {:foo.fnl "(fn target [] nil)\n(local M {})\n(fn M.field [x] x)\nM"
                            :main.fnl "(local foo (require :foo))\n(foo.target)"})
        [{: result}] (client:workspace-symbol "")]
    (check-names ["M" "M.field" "foo" "target"] result)
    (faith.= 6 (. result 2 :kind) "fields defined with fn are methods")
    (faith.= "M" (. result 2 :containerName)))

  (let [{: client} (create-client
                     {:foo.fnl "(fn target [] nil)\n(local M {})\n(fn M.field [x] x)\nM"
                      :main.fnl "(local foo (require :foo))\n(foo.target)"})
        [{: result}] (client:workspace-symbol "tar")]
    (check-names ["target"] result))

  nil)

(fn test-invalidation []
  (let [{: client : uri} (create-client "(local before 1)")
        [{: result}] (client:workspace-symbol "")]
    (check-names ["before"] (or result []))
    (client:change-text! uri [{:text "(local after 2)"}])
    (let [[{: result :as second}] (client:workspace-symbol "")]
      (check-names ["after"] (or result []))
      (faith.= nil (string.find (view second) "before" 1 true))))
  nil)

{: test-workspace-symbol
 : test-invalidation}
