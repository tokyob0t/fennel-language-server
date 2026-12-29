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
  (check "(local x| 200)" "```fennel\n200\n```")
  (check "(local |x 200)" "```fennel\n200\n```")
  (check "(local x 200)\n|x" "```fennel\n200\n```")
  (check "(local x 200)\nx|" "```fennel\n200\n```")
  (check "(local x| \"hello\")" "```fennel\n:hello\n```")
  (check "(local x| \"hello world\")" "```fennel\n\"hello world\"\n```")
  (check "(local x \"hello\")\nx|" "```fennel\n:hello\n```")
  (check "(local x \"hello world\")\nx|" "```fennel\n\"hello world\"\n```")
  (check "(local x| nil)" "```fennel\nnil\n```")
  (check "(local x| true)" "```fennel\ntrue\n```")
  (check "(local x| false)" "```fennel\nfalse\n```")
  nil)

(fn test-builtins []
  (check "(d|o nil)" "```fennel\n(do ...)\n```\n---\nA special form that evaluates forms in order and returns the last value, useful for grouping multiple side effects in a single-value position.\n\n```fennel\n(do\n  (print :starting)\n  (+ 1 2))\n```")
  (check "(|doto nil (print))" "```fennel\n(doto val ...)\n```\n---\nA macro that threads the same initial value through every form for side effects, then returns the original value.\n\n```fennel\n(doto (io.open :out.txt :w)\n  (: :write \"hello\")\n  (: :close))\n```\n---\nMacro expands to:\n```fennel\n(do (print nil) nil)\n```")
  (check "(le|t [x 10] 10)" "```fennel\n(let [name1 val1 ... nameN valN] ...)\n```\n---\nIntroduces immutable locals in a new scope and evaluates its body; the last form is returned. Supports sequential and key/value destructuring, `&` rest destructuring, `&as` capture of the original table, and parenthesized multiple-value binding.\n\n```fennel\n(let [[a b & rest] [1 2 3 4]\n      {:x x} {:x 10}\n      {: y } {:y 20}]\n  (+ a b x y (length rest)))\n```")
  (check "(case [1 2] (whe|re [a b] (= a 1)) :yes)" "```fennel\n(where pattern guards*)\n```\n---\nInside `case` or `match`, wrap a pattern in `(where pattern condition...)` to require all conditions to be truthy. Guards can also use `(where (or pattern...) condition...)` when the patterns bind the same names.\n\n```fennel\n(case [2 4]\n  (where [a b] (= 0 (% (+ a b) 2))) :even\n  _ :odd) ; => :even\n```")
  (check "(faccumulate|)"
         #(and ($:find "```fennel\n(faccumulate [sum 0 i 1 5]" 1 true)
               (not ($:find "```fnl" 1 true))))
  nil)

(fn test-globals []
  (check "(pri|nt :hello :world)" "```fennel\n(print ...)\n```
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
  (check "(local x print) (x| :hello :world)" "```fennel\n(x ...)\n```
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
  (check "(xpca|ll io.open debug.traceback :filename.txt)" "```fennel
(xpcall f msgh ?arg1 ...)
```
---
This function is similar to `pcall`,
except that it sets a new message handler `msgh`.")
  (check "(table.inser|t [] :message" #($:find "```fennel\n(table.insert list value)\n```" 1 true))
  nil)

(fn test-module []
  (check "coroutine.yie|ld"
         "```fennel\n(coroutine.yield ...)\n```\n---\nSuspends the execution of the calling coroutine.\nAny arguments to `yield` are passed as extra results to `resume`.")
  (check "string.cha|r"
         "```fennel\n(string.char ...)\n```\n---\nReceives zero or more integers.\nReturns a string with length equal to the number of arguments,\nin which each character has the internal numeric code equal\nto its corresponding argument.\n\nNumeric codes are not necessarily portable across platforms.")
  (check "(local x :hello)
          x.cha|r"
         "```fennel\n(x.char ...)\n```\n---\nReceives zero or more integers.\nReturns a string with length equal to the number of arguments,\nin which each character has the internal numeric code equal\nto its corresponding argument.\n\nNumeric codes are not necessarily portable across platforms."))


(fn test-functions []
  (check "(fn my-function| [arg1 arg2 arg3]
            (print arg1 arg2 arg3))"
         "```fennel\n(my-function arg1 arg2 arg3)\n```")
  (check "(fn my-function| [arg1 arg2 arg3]
            \"this is a doc string\"
            (print arg1 arg2 arg3))"
         "```fennel\n(my-function arg1 arg2 arg3)\n```\n---\nthis is a doc string")
  (check "(fn my-function [arg1 arg2 arg3]
            \"this is a doc string\"
            (print arg1 arg2 arg3))
          (|my-function)"
         "```fennel\n(my-function arg1 arg2 arg3)\n```\n---\nthis is a doc string")
  (check "(fn my-function [arg1 arg2 arg3]
            \"this is a doc string\"
            (print arg1 arg2 arg3))
          (my-function)|" nil)
  (check "(fn foo| [x ...]
            \"not a docstring, this gets returned\")"
         "```fennel\n(foo x ...)\n```")
  (check "(λ foo| [x ...]
            \"not a docstring, this gets returned\")"
         "```fennel\n(foo x ...)\n```")
  (check "(λ foo| [{: start : end}]
            :body)"
         "```fennel\n(foo {: end : start})\n```")
  (check "(λ foo| [{:list [a b c] :table {: d : e : f}}]
            :body)"
         "```fennel\n(foo {:list [a b c] :table {: d : e : f}})\n```")

  (check "(local x| print)" #($:find "print"))
  (check "(local x| (print))" nil)
  nil)

(fn test-multisym []
  (check "(local x {:foo 10}) x.foo|" "```fennel\n10\n```")
  (check "(local x {:foo 10}) x.|foo" "```fennel\n10\n```")
  (check "(local x {:foo 10}) x|.foo" "```fennel\n{:foo 10}\n```")
  (check "(local x {:foo 10}) |x.foo" "```fennel\n{:foo 10}\n```")
  (check "(local x {:foo \"hello\"}) x.foo|" "```fennel\n:hello\n```")

  (check "(let [x [10 {:foo \"hello\"}]]
            (case (values 10 x)
              (bar [_ {: foo}]) fo|o))" "```fennel\n:hello\n```")
  nil)

(fn test-crash []
  (check "|(local x {:foo \"hello\"}) x.foo" nil)
  (check "|\n(local x {:foo \"hello\"}) x.foo" nil)
  (check "print.my-cool-real-field|" nil)
  nil)

(fn test-multival []
  (check "(local (a| b) (values 1 2))" "```fennel\n1\n```")
  (check "(local (a |b) (values 1 2))" "```fennel\n2\n```")
  (check "(local (a| b) (do (values 1 2)))" "```fennel\n1\n```")
  (check "(local (a |b) (do (values 1 2)))" "```fennel\n2\n```")
  (check "(let [(x y z a) (do (do (values 1 (do (values (values 2 4) (do 3))))))]\n  (print x| y z a))" "```fennel\n1\n```")
  (check "(let [(x y z a) (do (do (values 1 (do (values (values 2 4) (do 3))))))]\n  (print x y| z a))" "```fennel\n2\n```")
  (check "(let [(x y z a) (do (do (values 1 (do (values (values 2 4) (do 3))))))]\n  (print x y z| a))" "```fennel\n3\n```")
  (check "(let [(x y z a) (do (do (values 1 (do (values (values 2 4) (do 3))))))]\n  (print x y z a|))" nil)
  nil)

(fn test-macro []
  (check "(macro bind [a b c]
            \"docstring!\"
            `(let [,a ,b] ,c))
          (bind x print |x)"
         #($:find "```fennel\n(x ...)\n```" 1 true))

  (check "(macro foo [a b c]
            \"docstring!\"
            `(,a ,b ,c))
          (fo|o print :hello :world)"
         "```fennel\n(foo a b c)\n```\n---\ndocstring!\n---\nMacro expands to:\n```fennel\n(print \"hello\" \"world\")\n```")
  ; (check {:main.fnl "(import-macros cool :cool)
  ;                    (coo|l.=)"
  ;         :cool.fnl ";; fennel-ls: macro-file
  ;                    {:= (λ [...] ...)}"}
  ;        "```fennel\n{:= (λ [...] ...)}\n```")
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
         "```fennel\n(my-macro x)\n```\n---\nA documented macro."
         (macro-config))
  ;; same through a namespaced import
  (check {:main.fnl "(import-macros m :macros)
                      (m.my-macro|)"}
         "```fennel\n(m.my-macro x)\n```\n---\nA documented macro."
         (macro-config))
  ;; the imported name itself documents the macro before any call
  (check {:main.fnl "(import-macros {: my-macro|} :macros)"}
         "```fennel\n(my-macro x)\n```\n---\nA documented macro."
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
         #($:find "```fennel\n(print ...)\n```" 1 true))
  ;; works in ` and ,
  (check ";; fennel-ls: macro-file
          `(,prin|t :hello)"
         #($:find "```fennel\n(print ...)\n```" 1 true))
  (check "#prin|t"
         #($:find "```fennel\n(print ...)\n```" 1 true))
  (check "(hash|fn (print :hello))"
         #($:find "```fennel\n(hashfn ...)\n```" 1 true))
  ;; You can use it ON the symbol
  (check "#|(print)"
         #($:find "```fennel\n(hashfn ...)\n```" 1 true))
  (check ";; fennel-ls: macro-file
          `|(print)"
         #($:find "```fennel\n(quote x)\n```" 1 true))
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
         "```fennel\n{:foo :bar}\n```")
  nil)

(fn test-mutation []
  (check "(local t {})
          (set t.k 10)
          t.k|"
         "```fennel\n10\n```")
  (check "(local t {})
          (tset t :k \"hi\")
          t.k|"
         "```fennel\n:hi\n```")
  (check "(local t {})
          (local y 10)
          (set t.k y)
          t.k|"
         "```fennel\n10\n```")
  (check "(local t {})
          (set t.k 1)
          (set t.k 2)
          t.k|"
         "```fennel\n2\n```")
  nil)

(fn test-search-step-limit []
  ;; cyclic field definitions resolve by default...
  (let [source "(local a {})\n(local b {:a a})\n(set a.b b)\na.b.a.b.a.b.a.b.a.b|"]
    (check source "```fennel\n{:a {...}}\n```")
    ;; ...and are abandoned when the budget is too small
    (check source nil {:search-step-limit 5}))
  nil)

(fn test-table-values []
  (check "(print |{:a 1 :b 2})" "```fennel\n{:a 1 :b 2}\n```")
  (check "(print |[1 2 3])" "```fennel\n[1 2 3]\n```")
  ;; symbols are resolved; nested tables stay summarized
  (check "(local t {:a 1})\n(print |{:x t :y 2})"
         "```fennel\n{:x {...} :y 2}\n```")
  nil)

(fn test-pcall []
  (check "(fn f [] {:a 1})\n(local (ok v) (pcall f))\nv|"
         "```fennel\n{:a 1}\n```")
  (check "(local (ok v) (pcall (fn [] 42)))\nv|"
         "```fennel\n42\n```")
  (check "(fn f [] {:a 1})\n(local (ok v) (pcall f))\nv.a|"
         "```fennel\n1\n```")
  ;; the status result is a boolean, so there is nothing useful to show
  (check "(fn f [] {:a 1})\n(local (ok v) (pcall f))\nok|" nil)
  nil)

(fn test-metatable-index []
  (check "(local proto {:a 1})\n(local t (setmetatable {} {:__index proto}))\nt|"
         "```fennel\n{:a 1}\n```")
  (check "(local proto {:a 1})\n(local t (setmetatable {} {:__index proto}))\nt.a|"
         "```fennel\n1\n```")
  (check "(local t (setmetatable {:b 3} {:__index {:y 2}}))\nt|"
         "```fennel\n{:b 3 :y 2}\n```")
  ;; wrappers around the same base table do not share inherited fields
  (check "(local base {})\n(local a (setmetatable base {:__index {:x 1}}))\n(local b (setmetatable base {:__index {:y 2}}))\na|"
         "```fennel\n{:x 1}\n```")
  (check "(local base {})\n(local a (setmetatable base {:__index {:x 1}}))\n(local b (setmetatable base {:__index {:y 2}}))\nb|"
         "```fennel\n{:y 2}\n```")
  nil)

(fn test-docset-returns []
  (let [opts {:libraries {:external true}}]
    ;; the returned document becomes the hover value of the assigned local
    (check "(local t (make-thing))\n|t"
           #($:find "A thing with methods." 1 true)
           opts)
    (check "(local t (make-thing))\nt.labe|l"
           "```fennel\n{}\n```\n---\nThe label."
           opts)
    ;; fields of the returned document resolve, including their own returns
    (check "(local t (make-thing))\n(local x (t:poke))\n|x"
           "```fennel\nstring\n```\n---\nThe poke result."
           opts)
    ;; multiple returns map to their positions
    (check "(local (a b) (split \"x\"))\n|a"
           "```fennel\nstring\n```\n---\nThe first half."
           opts)
    (check "(local (a b) (split \"x\"))\nb|"
           "```fennel\nstring\n```\n---\nThe second half."
           opts)
    ;; pcall success values use the same docset return metadata
    (check "(local (ok v) (pcall make-thing))\nv|"
           #($:find "A thing with methods." 1 true)
           opts))
  nil)

(fn test-call-returns []
  (check "(fn f [] {:a 1})\n(local x (f))\nx|" "```fennel\n{:a 1}\n```")
  (check "(fn f [] (if true {:a 1} nil))\n(local x (f))\nx|"
         "```fennel\n{:a 1}\n```")
  (check "(fn f [] (when true {:a 1}))\n(local x (f))\nx|"
         "```fennel\n{:a 1}\n```")
  (check "(fn f [] (or nil {:a 1}))\n(local x (f))\nx|"
         "```fennel\n{:a 1}\n```")
  (check "(fn f [] (and true {:a 1}))\n(local x (f))\nx|"
         "```fennel\n{:a 1}\n```")
  (check "(fn f [] (case 1 1 {:a 1} _ nil))\n(local x (f))\nx|"
         "```fennel\n{:a 1}\n```")
  ;; nested calls
  (check "(fn f [] {:a 1})\n(fn g [] (f))\n(local x (g))\nx.a|"
         "```fennel\n1\n```")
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
 : test-docset-returns
 : test-call-returns
 : test-pcall
 : test-metatable-index}
