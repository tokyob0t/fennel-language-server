(local faith (require :faith))
(local {: create-client : range-comparator} (require :test.utils))
(local {: null} (require :dkjson))

(fn check [file-contents expected-symbols]
  (let [{: client : uri} (create-client file-contents)
        [response] (client:document-symbol uri)]
    (if (not= null response.result)
      (do
        (table.sort response.result range-comparator)
        (faith.= expected-symbols response.result))
      (faith.= expected-symbols []))))

(λ pos [line character]
  {: line : character})

(λ range [start end]
  {: start : end})

(fn test-simple-locals []
  (check "(local x 10)"
         [{:name "x"
           :kind 13
           :range (range (pos 0 0) (pos 0 12))
           :selectionRange (range (pos 0 7) (pos 0 8))}])

  (check "(local y 20)
          (local z 30)"
         [{:name "y"
           :kind 13
           :range (range (pos 0 0) (pos 0 12))
           :selectionRange (range (pos 0 7) (pos 0 8))}
          {:name "z"
           :kind 13
           :range (range (pos 1 10) (pos 1 22))
           :selectionRange (range (pos 1 17) (pos 1 18))}])
  nil)

(fn test-functions []
  ;; `range` covers the whole form so clients can tell when the cursor is
  ;; inside the function, and `selectionRange` stays on the name.
  (check "(fn my-func [])"
         [{:name "my-func"
           :kind 12
           :range (range (pos 0 0) (pos 0 15))
           :selectionRange (range (pos 0 4) (pos 0 11))}])

  (check "(λ another-fn [x] x)"
         [{:name "another-fn"
           :kind 12
           :range (range (pos 0 0) (pos 0 21))
           :selectionRange (range (pos 0 4) (pos 0 14))
           :children
           [{:name "x"
             :kind 13
             :range (range (pos 0 16) (pos 0 17))
             :selectionRange (range (pos 0 16) (pos 0 17))}]}])
  nil)

(fn test-mixed []
  (check "(local x 10)
          (fn my-func [y] (+ x y))"
         [{:name "x"
           :kind 13
           :range (range (pos 0 0) (pos 0 12))
           :selectionRange (range (pos 0 7) (pos 0 8))}
          {:name "my-func"
           :kind 12
           :range (range (pos 1 10) (pos 1 34))
           :selectionRange (range (pos 1 14) (pos 1 21))
           :children
           [{:name "y"
             :kind 13
             :range (range (pos 1 23) (pos 1 24))
             :selectionRange (range (pos 1 23) (pos 1 24))}]}])
  nil)

(fn test-multi-sym-functions []
  (check "(local M {})
          (fn M.my-func [x] x)"
         [{:name "M"
           :kind 13
           :range (range (pos 0 0) (pos 0 12))
           :selectionRange (range (pos 0 7) (pos 0 8))}
          {:name "M.my-func"
           :kind 12
           :range (range (pos 1 10) (pos 1 30))
           :selectionRange (range (pos 1 14) (pos 1 23))
           :children
           [{:name "x"
             :kind 13
             :range (range (pos 1 25) (pos 1 26))
             :selectionRange (range (pos 1 25) (pos 1 26))}]}])

  (check "(local module {})
          (fn module.func1 [])
          (fn module.func2 [a b])"
         [{:name "module"
           :kind 13
           :range (range (pos 0 0) (pos 0 17))
           :selectionRange (range (pos 0 7) (pos 0 13))}
          {:name "module.func1"
           :kind 12
           :range (range (pos 1 10) (pos 1 30))
           :selectionRange (range (pos 1 14) (pos 1 26))}
          {:name "module.func2"
           :kind 12
           :range (range (pos 2 10) (pos 2 33))
           :selectionRange (range (pos 2 14) (pos 2 26))
           :children
           [{:name "a"
             :kind 13
             :range (range (pos 2 28) (pos 2 29))
             :selectionRange (range (pos 2 28) (pos 2 29))}
            {:name "b"
             :kind 13
             :range (range (pos 2 30) (pos 2 31))
             :selectionRange (range (pos 2 30) (pos 2 31))}]}])
  nil)

(fn test-nested-definitions []
  ;; Symbols defined inside another form become children, so sibling ranges
  ;; never overlap (`nvim-navic` assumes that when it binary-searches them).
  (check "(fn outer [a]
  (local inner (fn [b] (+ a b)))
  (inner 1))"
         [{:name "outer"
           :kind 12
           :range (range (pos 0 0) (pos 2 12))
           :selectionRange (range (pos 0 4) (pos 0 9))
           :children
           [{:name "a"
             :kind 13
             :range (range (pos 0 11) (pos 0 12))
             :selectionRange (range (pos 0 11) (pos 0 12))}
            {:name "inner"
             :kind 12
             :range (range (pos 1 2) (pos 1 32))
             :selectionRange (range (pos 1 9) (pos 1 14))
             :children
             [{:name "b"
               :kind 13
               :range (range (pos 1 20) (pos 1 21))
               :selectionRange (range (pos 1 20) (pos 1 21))}]}]}])
  nil)

{: test-simple-locals
 : test-functions
 : test-mixed
 : test-multi-sym-functions
 : test-nested-definitions}
