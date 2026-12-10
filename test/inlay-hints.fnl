(local faith (require :faith))
(local {: create-client
        : position-past-end-of-text} (require :test.utils))

(fn hints [source ?range]
  (let [{: client : uri : text} (create-client source)
        range (or ?range {:start {:line 0 :character 0}
                          :end (position-past-end-of-text text)})
        [{: result}] (client:inlay-hint uri range)]
    result))

(fn test-parameters []
  (faith.= [{:position {:line 1 :character 8}
             :label "t:" :kind 2 :paddingRight true}
            {:position {:line 1 :character 10}
             :label "k:" :kind 2 :paddingRight true}
            {:position {:line 1 :character 13}
             :label "v:" :kind 2 :paddingRight true}]
           (hints "(fn insert [t k v] nil)\n(insert t :k v)"))
  ;; `self` is implicit in a method call
  (faith.= [{:position {:line 2 :character 12}
             :label "x:" :kind 2 :paddingRight true}]
           (hints "(local obj {})\n(fn obj:method [self x] nil)\n(obj:method 1)"))
  nil)

(fn test-macro []
  (let [result (hints "(macro twice [form] `(do ,form ,form))\n(twice (print :hi))")]
    (faith.= 1 (length result))
    (faith.= "form:" (?. result 1 :label)))
  nil)

(fn test-special-forms []
  (faith.= [] (hints "(if true 1 2)"))
  (faith.= [] (hints "(local x 1)"))
  nil)

(fn test-docset []
  (let [result (hints "(string.sub \"hello\" 1 2)")]
    (faith.= ["s:" "i:" "j:"] (icollect [_ hint (ipairs result)] hint.label)))
  nil)

(fn test-range []
  (let [result (hints "(fn f [a b] nil)\n(f 1 2)"
                      {:start {:line 1 :character 3}
                       :end {:line 1 :character 4}})]
    (faith.= 1 (length result))
    (faith.= "a:" (?. result 1 :label)))
  nil)

{: test-parameters
 : test-macro
 : test-special-forms
 : test-docset
 : test-range}
