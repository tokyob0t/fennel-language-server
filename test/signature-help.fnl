(local faith (require :faith))
(local {: view} (require :fennel))
(local {: create-client} (require :test.utils))
(local {: null} (require :dkjson))

(λ check-signature [expected response]
  (match [expected response]
    [null null] nil
    [_ {:signatures [{:label signature : parameters}]}]
    (do
      (faith.= expected.signature signature)
      (faith.= expected.activeParameter response.activeParameter)
      (faith.= expected.parameters parameters))
    ;; fail
    _ (faith.is nil (.. "Invalid response: " (view response)))))

(fn check [file-contents expected ?config]
  (let [{: client : uri : cursor} (create-client file-contents nil ?config)
        [{: result}] (client:signature-help uri cursor)]
    (check-signature expected result)))

(local fn-signature "(fn ?name args ?docstring ...)")
(local fn-params [{:label [4 9]}
                  {:label [10 14]}
                  {:label [15 25]}
                  {:label [26 29]}])

(local err-signature "(error message ?level)")
(local err-params [{:label [7 14]}
                   {:label [15 21]}])

(local let-signature "(let [name1 val1 ... nameN valN] ...)")
(local let-params [{:label [5 32]}
                   {:label [33 36]}])

(local function-signature "(func arg1 arg2)")
(local function-params [{:label [6 10]}
                        {:label [11 15]}])

(fn test-fn-definition []
  (check "(fn |)"
         {:signature fn-signature
          :activeParameter 0
          :parameters fn-params})

  (check "(fn some-nam|)"
         {:signature fn-signature
          :activeParameter 0
          :parameters fn-params})

  (check "(fn some-name [|]"
         {:signature fn-signature
          :activeParameter 1
          :parameters fn-params})

  (check "(fn some-name [arg|])"
         {:signature fn-signature
          :activeParameter 1
          :parameters fn-params})

  (check "(fn some-name [arg1 arg2]
            \"docstring|\")"
         {:signature fn-signature
          :activeParameter 2
          :parameters fn-params})

  (check "(fn some-name [arg1 arg2]
            \"docstring\"
            |"
         {:signature fn-signature
          :activeParameter 2
          :parameters fn-params}))

(fn test-local-function []
  (check "(fn func [arg1 arg2] (print :hello))
          (func|)"
         {:signature function-signature
          :activeParameter nil
          :parameters function-params})

  (check "(fn func [arg1 arg2] (print :hello))
          (func |)"
         {:signature function-signature
          :activeParameter 0
          :parameters function-params})

  (check "(fn func [arg1 arg2] (print :hello))
          (func a1|)"
         {:signature function-signature
          :activeParameter 0
          :parameters function-params})

  (check "(fn func [arg1 arg2] (print :hello))
          (func a|1 a2)"
         {:signature function-signature
          :activeParameter 0
          :parameters function-params})

  (check "(fn func [arg1 arg2] (print :hello))
          (func a1 a2|)"
         {:signature function-signature
          :activeParameter 1
          :parameters function-params})

  (check "(fn func [arg1 arg2] (print :hello))
          (func a1 a|2)"
         {:signature function-signature
          :activeParameter 1
          :parameters function-params}))

(fn test-literal-arguments []
  (local signature "(func a b c)")
  (local parameters [{:label [6 7]} {:label [8 9]} {:label [10 11]}])
  (local prefix "(fn func [a b c] nil)\n")
  (each [_ [source active] (ipairs [["(func 1|)" 0]
                                    ["(func 1 |)" 1]
                                    ["(func 1 2|)" 1]
                                    ["(func 1 2 |)" 2]
                                    ["(func 1 2 3|)" 2]
                                    ["(func \"x\" |)" 1]])]
    (check (.. prefix source)
           {:signature signature :activeParameter active :parameters parameters}))
  nil)

(fn test-zero-arguments []
  (check "(fn func [] :ok)
          (func |)"
         {:signature "(func )"
          :activeParameter nil
          :parameters []})

  (check "(fn func [] :ok)
          (func|)"
         {:signature "(func )"
          :activeParameter nil
          :parameters []}))

(fn test-clamping []
  (check "(fn func [a] nil)
          (func 1 2 3 |)"
         {:signature "(func a)"
          :activeParameter 0
          :parameters [{:label [6 7]}]}))

(fn test-nested-call []
  (check "(fn outer [a b] nil)
          (fn inner [x y] nil)
          (outer (inner 1 |))"
         {:signature "(inner x y)"
          :activeParameter 1
          :parameters [{:label [7 8]} {:label [9 10]}]}))

(fn test-literals []
  (check "(fn func [arg1 arg2] (print :hello))
          (func arg 10|2)"
         {:signature function-signature
          :activeParameter 1
          :parameters function-params})

  (check "(fn func [arg1 arg2] (print :hello))
          (func arg \"10|2\")"
         {:signature function-signature
          :activeParameter 1
          :parameters function-params}))

(fn test-vararg []
  (local or-params [{:label [4 5]}
                    {:label [6 7]}
                    {:label [8 11]}])

  (check "(or a b|)"
         {:signature "(or a b ...)"
          :activeParameter 1
          :parameters or-params})

  (check "(or a b c|)"
         {:signature "(or a b ...)"
          :activeParameter 2
          :parameters or-params})

  (check "(or a b c d e|)"
         {:signature "(or a b ...)"
          :activeParameter 2
          :parameters or-params}))

(fn test-lua-builtin []
  (check "(error msg|)"
         {:signature err-signature
          :activeParameter 0
          :parameters err-params})

  (check "(error msg lvl|)"
         {:signature err-signature
          :activeParameter 1
          :parameters err-params})

  (check "(error msg lvl extr|)"
         {:signature err-signature
          :activeParameter 1
          :parameters err-params}))

(fn test-multisym []
  (check "(table.concat tbl s|)"
         {:signature "(table.concat list ?sep ?i ?j)"
          :activeParameter 1
          :parameters [{:label [14 18]}
                       {:label [19 23]}
                       {:label [24 26]}
                       {:label [27 29]}]}))

(fn test-destructuring-arg []
  (local dstr-params [{:label [6 19]}
                      {:label [20 24]}])

  (check "(fn dstr [{:field name} arg2] {})
          (dstr |)"
         {:signature "(dstr {:field name} arg2)"
          :activeParameter 0
          :parameters dstr-params})

  (check "(fn dstr [{:field name} arg2] {})
          (dstr arg1 ar|)"
         {:signature "(dstr {:field name} arg2)"
          :activeParameter 1
          :parameters dstr-params})

  (check "(fn dstr [{:field |} arg2] {})"
         {:signature fn-signature
          :activeParameter 1
          :parameters fn-params}))

(fn test-binding-form []
  (local each-signature "(each [vals... iterator] ...)")
  (local each-params [{:label [6 24]}
                      {:label [25 28]}])

  (check "(each |)"
         {:signature each-signature
          :activeParameter 0
          :parameters each-params})

  (check "(each [|])"
         {:signature each-signature
          :activeParameter 0
          :parameters each-params})

  (check "(each [k val|])"
         {:signature each-signature
          :activeParameter 0
          :parameters each-params})

  (check "(let [a 0]
            (error |))"
         {:signature err-signature
          :activeParameter 0
          :parameters err-params})

  (check "(let [a|] (error))"
         {:signature let-signature
          :activeParameter 0
          :parameters let-params}))

(fn test-indirect-definition []
  (check "(let [a error]
            (a |))"
         {:signature err-signature
          :activeParameter 0
          :parameters err-params}))

(fn test-destructuring-binding []
  (check "(let [(a b|) {}]"
         {:signature let-signature
          :activeParameter 0
          :parameters let-params})

  (check "(let [(a {:b |}) {}]"
         {:signature let-signature
          :activeParameter 0
          :parameters let-params})

  (check "(let [{:field |} {}]"
         {:signature let-signature
          :activeParameter 0
          :parameters let-params})

  (check "(let [{:field {: nested |"
         {:signature let-signature
          :activeParameter 0
          :parameters let-params})

  (check "(let [{:field {: nested &as |}} {}]"
         {:signature let-signature
          :activeParameter 0
          :parameters let-params}))

(fn test-not-a-function []
  (check "(local x []) (x |)"
         null))

(fn test-macro []
  ;; a macro defined in the same file
  (check "(macro add [a b]
            \"Adds two values.\"
            `(+ ,a ,b))
          (add x |)"
         {:signature "(add a b)"
          :activeParameter 1
          :parameters [{:label [5 6]} {:label [7 8]}]})
  ;; a macro imported from the macro path
  (check {:main.fnl "(import-macros {: my-macro} :macro-module)
                      (my-macro |)"}
         {:signature "(my-macro x)"
          :activeParameter 0
          :parameters [{:label [10 11]}]}
         ;; the native macro loader reads from disk, so the fixture can't be preloaded
         {:macro-path (.. (or (os.getenv :PWD) ".") "/test/fixtures/?.fnlm")})
  ;; a macro call that expands still shows the macro's signature
  (check {:main.fnl "(import-macros {: my-macro} :macro-module)
                      (my-macro \"hi\" |)"}
         {:signature "(my-macro x)"
          :activeParameter 0
          :parameters [{:label [10 11]}]}
         {:macro-path (.. (or (os.getenv :PWD) ".") "/test/fixtures/?.fnlm")})
  nil)

{: test-fn-definition
 : test-local-function
 : test-literal-arguments
 : test-zero-arguments
 : test-clamping
 : test-nested-call
 : test-literals
 : test-vararg
 : test-lua-builtin
 : test-multisym
 : test-destructuring-arg
 : test-binding-form
 : test-indirect-definition
 : test-destructuring-binding
 : test-not-a-function
 : test-macro}
