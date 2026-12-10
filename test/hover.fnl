(local faith (require :faith))
(local {: view} (require :fennel))
(local {: create-client} (require :test.utils))
(local {: null} (require :dkjson))

(fn check [file-contents ?response-string ?opts]
  (let [{: client : uri : cursor} (create-client file-contents nil ?opts)
        [message] (client:hover uri cursor)]
    (if (= (type ?response-string) :string)
      (faith.= ?response-string (?. message :result :contents :value)
               (.. "Invalid hover message\nfrom:    " (view file-contents)))
      (= (type ?response-string) :function)
      (faith.is (-?> (?. message :result :contents :value) ?response-string)
               (.. "Invalid hover message:\n"
                   (or (?. message :result :contents :value) "nil")
                   "\nfrom:    " (view file-contents)))


      (faith.= null message.result))))

(fn test-literals []
  (check "(local x| 200)" "```fnl\n200\n```")
  (check "(local |x 200)" "```fnl\n200\n```")
  (check "(local x 200)\n|x" "```fnl\n200\n```")
  (check "(local x 200)\nx|" "```fnl\n200\n```")
  (check "(local x| \"hello\")" "```fnl\n:hello\n```")
  (check "(local x| \"hello world\")" "```fnl\n\"hello world\"\n```")
  (check "(local x \"hello\")\nx|" "```fnl\n:hello\n```")
  (check "(local x \"hello world\")\nx|" "```fnl\n\"hello world\"\n```")
  (check "(local x| nil)" "```fnl\nnil\n```")
  (check "(local x| true)" "```fnl\ntrue\n```")
  (check "(local x| false)" "```fnl\nfalse\n```")
  nil)

(fn test-builtins []
  (check "(d|o nil)" "```fnl\n(do ...)\n```\n---\nEvaluate multiple forms; return last value.")
  (check "(|doto nil (print))" "```fnl\n(doto val ...)\n```\n---\nEvaluate val and splice it into the first argument of subsequent forms.\n---\nMacro expands to:\n```fnl\n(do (print nil) nil)\n```")
  (check "(le|t [x 10] 10)" "```fnl\n(let [name1 val1 ... nameN valN] ...)\n```\n---\nIntroduces a new scope in which a given set of local bindings are used.")
  nil)

(fn test-globals []
  (check "(pri|nt :hello :world)" "```fnl\n(print ...)\n```
---
Receives any number of arguments
and prints their values to `stdout`,
converting each argument to a string
following the same rules of `tostring`.

The function `print` is not intended for formatted output,
but only as a quick way to show a value,
for instance for debugging.
For complete control over the output,
use `string.format` and `io.write`.")
  (check "(local x print) (x| :hello :world)" "```fnl\n(x ...)\n```
---
Receives any number of arguments
and prints their values to `stdout`,
converting each argument to a string
following the same rules of `tostring`.

The function `print` is not intended for formatted output,
but only as a quick way to show a value,
for instance for debugging.
For complete control over the output,
use `string.format` and `io.write`.")
  (check "(xpca|ll io.open debug.traceback :filename.txt)" "```fnl
(xpcall f msgh ?arg1 ...)
```
---
This function is similar to `pcall`,
except that it sets a new message handler `msgh`.")
  (check "(table.inser|t [] :message" #($:find "```fnl\n(table.insert list value)\n```" 1 true))
  nil)

(fn test-module []
  (check "coroutine.yie|ld"
         "```fnl\n(coroutine.yield ...)\n```\n---\nSuspends the execution of the calling coroutine.\nAny arguments to `yield` are passed as extra results to `resume`.")
  (check "string.cha|r"
         "```fnl\n(string.char ...)\n```\n---\nReceives zero or more integers.\nReturns a string with length equal to the number of arguments,\nin which each character has the internal numeric code equal\nto its corresponding argument.\n\nNumeric codes are not necessarily portable across platforms.")
  (check "(local x :hello)
          x.cha|r"
         "```fnl\n(x.char ...)\n```\n---\nReceives zero or more integers.\nReturns a string with length equal to the number of arguments,\nin which each character has the internal numeric code equal\nto its corresponding argument.\n\nNumeric codes are not necessarily portable across platforms."))


(fn test-functions []
  (check "(fn my-function| [arg1 arg2 arg3]
            (print arg1 arg2 arg3))"
         "```fnl\n(my-function arg1 arg2 arg3)\n```")
  (check "(fn my-function| [arg1 arg2 arg3]
            \"this is a doc string\"
            (print arg1 arg2 arg3))"
         "```fnl\n(my-function arg1 arg2 arg3)\n```\n---\nthis is a doc string")
  (check "(fn my-function [arg1 arg2 arg3]
            \"this is a doc string\"
            (print arg1 arg2 arg3))
          (|my-function)"
         "```fnl\n(my-function arg1 arg2 arg3)\n```\n---\nthis is a doc string")
  (check "(fn my-function [arg1 arg2 arg3]
            \"this is a doc string\"
            (print arg1 arg2 arg3))
          (my-function)|" nil)
  (check "(fn foo| [x ...]
            \"not a docstring, this gets returned\")"
         "```fnl\n(foo x ...)\n```")
  (check "(λ foo| [x ...]
            \"not a docstring, this gets returned\")"
         "```fnl\n(foo x ...)\n```")
  (check "(λ foo| [{: start : end}]
            :body)"
         "```fnl\n(foo {: end : start})\n```")
  (check "(λ foo| [{:list [a b c] :table {: d : e : f}}]
            :body)"
         "```fnl\n(foo {:list [a b c] :table {: d : e : f}})\n```")

  (check "(local x| print)" #($:find "print"))
  (check "(local x| (print))" nil)
  nil)

(fn test-multisym []
  (check "(local x {:foo 10}) x.foo|" "```fnl\n10\n```")
  (check "(local x {:foo 10}) x.|foo" "```fnl\n10\n```")
  (check "(local x {:foo 10}) x|.foo" "```fnl\n{:foo 10}\n```")
  (check "(local x {:foo 10}) |x.foo" "```fnl\n{:foo 10}\n```")
  (check "(local x {:foo \"hello\"}) x.foo|" "```fnl\n:hello\n```")

  (check "(let [x [10 {:foo \"hello\"}]]
            (case (values 10 x)
              (bar [_ {: foo}]) fo|o))" "```fnl\n:hello\n```")
  nil)

(fn test-crash []
  (check "|(local x {:foo \"hello\"}) x.foo" nil)
  (check "|\n(local x {:foo \"hello\"}) x.foo" nil)
  (check "print.my-cool-real-field|" nil)
  nil)

(fn test-multival []
  (check "(local (a| b) (values 1 2))" "```fnl\n1\n```")
  (check "(local (a |b) (values 1 2))" "```fnl\n2\n```")
  (check "(local (a| b) (do (values 1 2)))" "```fnl\n1\n```")
  (check "(local (a |b) (do (values 1 2)))" "```fnl\n2\n```")
  (check "(let [(x y z a) (do (do (values 1 (do (values (values 2 4) (do 3))))))]\n  (print x| y z a))" "```fnl\n1\n```")
  (check "(let [(x y z a) (do (do (values 1 (do (values (values 2 4) (do 3))))))]\n  (print x y| z a))" "```fnl\n2\n```")
  (check "(let [(x y z a) (do (do (values 1 (do (values (values 2 4) (do 3))))))]\n  (print x y z| a))" "```fnl\n3\n```")
  (check "(let [(x y z a) (do (do (values 1 (do (values (values 2 4) (do 3))))))]\n  (print x y z a|))" nil)
  nil)

(fn test-macro []
  (check "(macro bind [a b c]
            \"docstring!\"
            `(let [,a ,b] ,c))
          (bind x print |x)"
         #($:find "```fnl\n(x ...)\n```" 1 true))

  (check "(macro foo [a b c]
            \"docstring!\"
            `(,a ,b ,c))
          (fo|o print :hello :world)"
         "```fnl\n(foo a b c)\n```\n---\ndocstring!\n---\nMacro expands to:\n```fnl\n(print \"hello\" \"world\")\n```")
  ; (check {:main.fnl "(import-macros cool :cool)
  ;                    (coo|l.=)"
  ;         :cool.fnl ";; fennel-ls: macro-file
  ;                    {:= (λ [...] ...)}"}
  ;        "```fnl\n{:= (λ [...] ...)}\n```")
  nil)

(fn macro-config []
  ;; the native macro loader reads from disk, so this one can't be preloaded
  {:macro-path (.. (or (os.getenv :PWD) ".") "/test/fixtures/?.fnlm")})

(fn test-macro-module []
  ;; the docs are available while the call is still incomplete: the macro
  ;; failed its assert-compile, so it never expanded, but the import bound it
  ;; in the compiler's scope
  (check {:main.fnl "(import-macros {: my-macro} :macros)
                      (my-macro|)"}
         "```fnl\n(my-macro x)\n```\n---\nA documented macro."
         (macro-config))
  ;; same through a namespaced import
  (check {:main.fnl "(import-macros m :macros)
                      (m.my-macro|)"}
         "```fnl\n(m.my-macro x)\n```\n---\nA documented macro."
         (macro-config))
  ;; the imported name itself documents the macro before any call
  (check {:main.fnl "(import-macros {: my-macro|} :macros)"}
         "```fnl\n(my-macro x)\n```\n---\nA documented macro."
         (macro-config))
  ;; a call that does expand still reports the expansion
  (check {:main.fnl "(import-macros {: my-macro} :macros)
                      (my-macro| \"hi\")"}
         #($:find "Macro expands to" 1 true)
         (macro-config))
  nil)

(fn test-reader []
  ;; works in #
  (check "#(prin|t :hello)"
         #($:find "```fnl\n(print ...)\n```" 1 true))
  ;; works in ` and ,
  (check ";; fennel-ls: macro-file
          `(,prin|t :hello)"
         #($:find "```fnl\n(print ...)\n```" 1 true))
  (check "#prin|t"
         #($:find "```fnl\n(print ...)\n```" 1 true))
  (check "(hash|fn (print :hello))"
         #($:find "```fnl\n(hashfn ...)\n```" 1 true))
  ;; You can use it ON the symbol
  (check "#|(print)"
         #($:find "```fnl\n(hashfn ...)\n```" 1 true))
  (check ";; fennel-ls: macro-file
          `|(print)"
         #($:find "```fnl\n(quote x)\n```" 1 true))
  nil)

(fn test-libraries []
  (check "(trans|late \"hello\" :en :zh)"
         #($:find "convert from one lanugage to another")
         {:libraries {:external true}})
  ;; evil docsets should error when you try to use them!
  (faith.is (case (pcall check "(trans|late \"hello\" :en :zh)"
                         #($:find "eat your files")
                         {:libraries {:evil true}})
              true false
              _ true))
  nil)

(fn test-destructure []
  (check "(local {: field} {:field {:foo :bar}})
          field|"
         "```fnl\n{:foo :bar}\n```")
  nil)

(fn test-mutation []
  (check "(local t {})
          (set t.k 10)
          t.k|"
         "```fnl\n10\n```")
  (check "(local t {})
          (tset t :k \"hi\")
          t.k|"
         "```fnl\n:hi\n```")
  (check "(local t {})
          (local y 10)
          (set t.k y)
          t.k|"
         "```fnl\n10\n```")
  (check "(local t {})
          (set t.k 1)
          (set t.k 2)
          t.k|"
         "```fnl\n2\n```")
  nil)

(fn test-search-step-limit []
  ;; cyclic field definitions resolve by default...
  (let [source "(local a {})\n(local b {:a a})\n(set a.b b)\na.b.a.b.a.b.a.b.a.b|"]
    (check source "```fnl\n{:a {...}}\n```")
    ;; ...and are abandoned when the budget is too small
    (check source nil {:search-step-limit 5}))
  nil)

(fn test-table-values []
  (check "(print |{:a 1 :b 2})" "```fnl\n{:a 1 :b 2}\n```")
  (check "(print |[1 2 3])" "```fnl\n[1 2 3]\n```")
  ;; symbols are resolved; nested tables stay summarized
  (check "(local t {:a 1})\n(print |{:x t :y 2})"
         "```fnl\n{:x {...} :y 2}\n```")
  nil)

(fn test-pcall []
  (check "(fn f [] {:a 1})\n(local (ok v) (pcall f))\nv|"
         "```fnl\n{:a 1}\n```")
  (check "(local (ok v) (pcall (fn [] 42)))\nv|"
         "```fnl\n42\n```")
  (check "(fn f [] {:a 1})\n(local (ok v) (pcall f))\nv.a|"
         "```fnl\n1\n```")
  ;; the status result is a boolean, so there is nothing useful to show
  (check "(fn f [] {:a 1})\n(local (ok v) (pcall f))\nok|" nil)
  nil)

(fn test-metatable-index []
  (check "(local proto {:a 1})\n(local t (setmetatable {} {:__index proto}))\nt|"
         "```fnl\n{:a 1}\n```")
  (check "(local proto {:a 1})\n(local t (setmetatable {} {:__index proto}))\nt.a|"
         "```fnl\n1\n```")
  (check "(local t (setmetatable {:b 3} {:__index {:y 2}}))\nt|"
         "```fnl\n{:b 3 :y 2}\n```")
  ;; wrappers around the same base table do not share inherited fields
  (check "(local base {})\n(local a (setmetatable base {:__index {:x 1}}))\n(local b (setmetatable base {:__index {:y 2}}))\na|"
         "```fnl\n{:x 1}\n```")
  (check "(local base {})\n(local a (setmetatable base {:__index {:x 1}}))\n(local b (setmetatable base {:__index {:y 2}}))\nb|"
         "```fnl\n{:y 2}\n```")
  nil)

(fn test-call-returns []
  (check "(fn f [] {:a 1})\n(local x (f))\nx|" "```fnl\n{:a 1}\n```")
  (check "(fn f [] (if true {:a 1} nil))\n(local x (f))\nx|"
         "```fnl\n{:a 1}\n```")
  (check "(fn f [] (when true {:a 1}))\n(local x (f))\nx|"
         "```fnl\n{:a 1}\n```")
  (check "(fn f [] (or nil {:a 1}))\n(local x (f))\nx|"
         "```fnl\n{:a 1}\n```")
  (check "(fn f [] (and true {:a 1}))\n(local x (f))\nx|"
         "```fnl\n{:a 1}\n```")
  (check "(fn f [] (case 1 1 {:a 1} _ nil))\n(local x (f))\nx|"
         "```fnl\n{:a 1}\n```")
  ;; nested calls
  (check "(fn f [] {:a 1})\n(fn g [] (f))\n(local x (g))\nx.a|"
         "```fnl\n1\n```")
  ;; branches that disagree stay unknown
  (check "(fn f [] (if true {:a 1} {:b 2}))\n(local x (f))\nx|" nil)
  nil)

{: test-literals
 : test-builtins
 : test-globals
 : test-module
 : test-functions
 : test-multisym
 : test-crash
 : test-multival
 : test-macro
 : test-macro-module
 : test-reader
 : test-libraries
 : test-destructure
 : test-mutation
 : test-search-step-limit
 : test-table-values
 : test-call-returns
 : test-pcall
 : test-metatable-index}
