# Fennel Reference Summary

A condensed summary of the official [Fennel reference](https://fennel-lang.org/reference). It covers the core syntax, built-in forms, macros, compiler environment, and deprecated constructs. This is not a tutorial; see the official reference for complete details.

## Syntax

Fennel syntax uses parentheses for lists and calls, curly braces for key/value tables, and square brackets for sequential tables. Numbers and strings follow Lua syntax (with `_` digit separators in numbers), identifiers support many more characters than Lua, and symbols with `.` or `:` are multi-symbols for field access and method calls. Whitespace and `;` comments are ignored; reader shorthands expand `#foo` to `(hashfn foo)`, `` `foo `` to `(quote foo)`, and `,foo` to `(unquote foo)`.

## Functions

### `fn` function

Defines a function with argument names in square brackets; missing arguments receive `nil`, excess arguments are ignored, and the last body form is returned. An optional name binds the function as a local or inserts it into a table field. Functions support tail-call optimization.

```fennel
(fn add [x y]
  (+ x y))
```

### `lambda`/`λ` nil-checked function

A macro like `fn`, but it raises a runtime error if a declared argument is `nil`; prefix an argument with `?` to allow `nil` explicitly. `λ` is an alias for `lambda`.

```fennel
(lambda greet [name ?title]
  (.. "Hello, " (or ?title "") name))
```

### Docstrings and metadata

`fn`, `lambda`, `λ`, and `macro` accept an optional docstring and metadata table. Docstrings are exposed through `fennel.doc` and metadata APIs; `fnl/docstring` and `fnl/arglist` are the standard keys, and arbitrary metadata keys are allowed. Metadata literals must be side-effect-free.

```fennel
(fn add [x y]
  "Add two numbers."
  {:deprecated "v2.0.0"}
  (+ x y))
```

### Hash function literal shorthand

`#(...)` and `hashfn` create an anonymous single-form function with implicit arguments `$1` through `$9`, `$` as an alias for `$1`, and `$...` for varargs. There is no implicit `do` in the body.

```fennel
#(+ $1 $2)
#[$1 $2 $3]
```

### `partial` partial application

A macro that returns a new function with some leading arguments already filled in. Calling it invokes the underlying function immediately rather than waiting for a fixed argument count.

```fennel
(local add5 (partial + 5))
(add5 10) ; => 15
```

## Binding

### `let` scoped locals

Introduces immutable locals in a new scope and evaluates its body; the last form is returned. Supports sequential and key/value destructuring, `&` rest destructuring, `&as` capture of the original table, and parenthesized multiple-value binding.

```fennel
(let [[a b & rest] [1 2 3 4]
      {:x x} {:x 10}
      {: y } {:y 20}]
  (+ a b x y (length rest)))
```

### `local` declare local

Introduces an immutable local in the current scope without a body; typically used at file top level. Supports destructuring.

```fennel
(local answer 42)
```

### `case` pattern matching

A macro that evaluates a value and searches pattern/body clauses in order. Patterns can match literals, tables, sequential tables, and symbols; symbols without `?` or `_` match non-`nil` values, repeated symbols require equal values, and a table pattern can use `&` for the remainder. It returns `nil` when no clause matches.

```fennel
(case [1 2]
  [a b] (+ a b)
  _ :no-match) ; => 3
```

#### Guard Clauses

Inside `case` or `match`, wrap a pattern in `(where pattern condition...)` to require all conditions to be truthy. Guards can also use `(where (or pattern...) condition...)` when the patterns bind the same names.

```fennel
(case [2 4]
  (where [a b] (= 0 (% (+ a b) 2))) :even
  _ :odd) ; => :even
```

#### Binding Pinning

`case` creates fresh bindings inside patterns. To match against an existing outer local, use `(where [(= binding-name)])`; pinning is only valid inside `where` in `case`.

```fennel
(let [x 1]
  (case [1]
    (where [(= x)]) :matched
    _ :no-match)) ; => :matched
```

### `match` pattern matching

A macro equivalent to `case`, except existing outer symbols in patterns are always pinned automatically. Use `?` to create a fresh binding instead when an existing name is `nil`.

```fennel
(let [x 1]
  (match [1 2]
    [x y] (+ x y)
    _ :no-match)) ; => 3
```

### `case-try` for matching multiple steps

A macro for chained pattern matching: each matching body's value is matched against the next pattern. A trailing `(catch pattern body ...)` handles mismatches as a fallback; without `catch`, a mismatch returns the mismatched value.

```fennel
(case-try (values :ok 10)
  (:ok value) (+ value 1)
  (catch (_ err) (print err)))
```

### `match-try` for matching multiple steps

Like `case-try`, but uses `match` semantics, so values in `catch` are pinned to bindings from the original steps.

```fennel
(match-try (values 1 2)
  (a b) (+ a b)
  (catch _ :failed))
```

### `var` declare local variable

Introduces a mutable local in the current scope, allowing later assignments with `set`. Supports destructuring.

```fennel
(var counter 0)
(set counter (+ counter 1))
```

### `set` set local variable or table field

Assigns to a `var` local or a table field, and supports destructuring. It cannot assign to globals or immutable `let`/`local` bindings. Use `(. tbl field)` for dynamic field names.

```fennel
(var x 1)
(set x 2)
(let [t {:a 1}]
  (set t.a 2)
  t)
```

### `tset` set table field

Sets one or more nested fields of a table. It is largely redundant with `set` since Fennel 1.5.0, but works with `doto` where `set` does not.

```fennel
(let [t {:a {}}]
  (tset t :a :b 2)
  t) ; => {:a {:b 2}}
```

### `with-open` bind and auto-close file handles

A macro that binds closable values and calls `(value:close)` on each after the body or on error, ensuring handles close without waiting for garbage collection. Bindings must be symbols; `--to-be-closed` can use Lua 5.4's native closing behavior.

```fennel
(with-open [f (io.open :input.txt)]
  (f:read :*a))
```

### `pick-values` emit exactly n values

Produces exactly `n` values from an expression, padding with `nil` or discarding extra values. Useful when composing functions with multiple returns and varargs.

```fennel
(pick-values 2 (values :a :b :c)) ; => :a :b
```

## Flow Control

### `if` conditional

A special form that evaluates condition/body pairs in order and returns the matching body's value. With an odd number of arguments, the last argument is the fallback; only `nil` and `false` are falsey.

```fennel
(if (> x 0) :positive
    (= x 0) :zero
    :negative)
```

### `when` single side-effecting conditional

A macro that evaluates its body only when the condition is truthy, returning the last body value or `nil`. Intended for side effects.

```fennel
(when (> x 0)
  (print "positive")
  x)
```

### `each` general iteration

A special form that runs the body once per value produced by an iterator, binding any number of values; commonly used with `ipairs` and `pairs`. It supports `&until` for early termination and returns `nil`.

```fennel
(each [key value (pairs {:a 1 :b 2})]
  (print key value))
```

### `for` numeric loop

A special form that counts from `start` to `stop` inclusive with an optional step, evaluating the body each iteration. It supports `&until` and returns `nil`.

```fennel
(for [i 1 5 2]
  (print i))
```

### `while` good old while loop

A special form that repeatedly evaluates a body while the condition is truthy, using a native Lua `while` loop. Returns `nil`.

```fennel
(var n 0)
(while (< n 3)
  (set n (+ n 1)))
```

### `do` evaluate multiple forms returning last value

A special form that evaluates forms in order and returns the last value, useful for grouping multiple side effects in a single-value position.

```fennel
(do
  (print :starting)
  (+ 1 2))
```

## Data

### operators

Built-in special forms for boolean (`and`, `or`, `not`), arithmetic (`+`, `-`, `*`, `/`, `//`, `%`, `^`), comparison (`>`, `<`, `>=`, `<=`, `=`, `not=`), and bitwise (`lshift`, `rshift`, `band`, `bor`, `bxor`, `bnot`) operations. They accept fixed compile-time argument counts; `//` and native bitwise operators require Lua 5.3+ or `--use-bit-lib`/LuaJIT support.

```fennel
(+ 1 2 3)
(= 2 2)
(band 7 3)
```

### `..` string concatenation

Concatenates arguments into one string, coercing numbers to strings but not other types. Like operators, it is limited to compile-time-known argument counts.

```fennel
(.. "Hello" " " "world" 7) ; => "Hello world7"
```

### `length` string or table length

Returns the length of a string or table. Length of a table with gaps is undefined and may reflect any boundary between `nil` and non-`nil`.

```fennel
(length "abc") ; => 3
(length [1 2 3]) ; => 3
```

### `.` table lookup

Looks up a key in a table, supporting nested lookups with additional arguments. Static field names can use `tbl.field` shorthand.

```fennel
(. tbl :field)
(. tbl :a 2)
```

### Nil-safe `?.` table lookup

A macro for table lookup that short-circuits to `nil` if any intermediate key in a nested lookup is missing.

```fennel
(?. {:a [1 2 3]} :a 2) ; => 3
(?. {:a [1 2 3]} :missing :x) ; => nil
```

### `icollect`, `collect` table comprehension macros

Macros that build tables by iterating with an `each`-style binding table. `icollect` returns a sequence and omits `nil` results; `collect` returns a key/value table and expects a key and value (or two returned values). Both support `&until` and `&into`.

```fennel
(icollect [_ n (ipairs [1 2 3])]
  (* n n)) ; => [1 4 9]

(collect [k v (pairs {:a 1 :b 2})]
  (values k (* v 10))) ; => {:a 10 :b 20}
```

### `accumulate` iterator accumulation

A macro that reduces over an iterator, starting from an accumulator value and updating it with the body result on each iteration. Supports `&until`.

```fennel
(accumulate [sum 0
             _ n (ipairs [1 2 3])]
  (+ sum n)) ; => 6
```

### `faccumulate` range accumulation

A macro like `accumulate`, but iterates over a numeric range using `for`-style bindings. Supports `&until`.

```fennel
(faccumulate [sum 0 i 1 5]
  (+ sum i)) ; => 15
```

### `fcollect` range comprehension macro

A macro like `icollect`, but iterates over a numeric range using `for`-style bindings. Supports `&into` and `&until`.

```fennel
(fcollect [i 1 5]
  (* i i)) ; => [1 4 9 16 25]
```

### `values` multi-valued return

Returns multiple values from an expression, commonly used to signal failure with `nil` plus a message. It is a special form that propagates multiple values.

```fennel
(fn parse [x]
  (if x
      (tonumber x)
      (values nil "missing input")))
```

## Other

### `:` method call

Calls a method on a table, passing the table as the first argument. Use `tbl:method args` for static method names or `(: tbl method args)` for dynamic method names.

```fennel
(file:write "hello")
(: file method-name "hello")
```

### `->`, `->>`, `-?>`, and `-?>>` threading macros

Macros that pass a value through a series of forms. `->` inserts the previous value as the first argument; `->>` inserts it as the last. `-?>` and `-?>>` behave similarly but stop and return `nil`/`false` if an intermediate result is falsey.

```fennel
(-> 5
    (+ 3)
    (* 2)) ; => 16

(-?> {:a {:b 2}}
     (. :a)
     (. :b)) ; => 2
```

### `doto`

A macro that threads the same initial value through every form for side effects, then returns the original value.

```fennel
(doto (io.open :out.txt :w)
  (: :write "hello")
  (: :close))
```

### `tail!`

Asserts that its argument is evaluated in tail position, causing a compile error if the call is moved out of tail position. Useful when code depends on tail-call optimization.

```fennel
(fn loop [n]
  (if (= n 0)
      :done
      (tail! (loop (- n 1)))))
```

### `include`

A compile-time form that loads a Fennel or Lua module specified as a string literal and embeds it in the output so a later `require` loads it from `package.preload`. Prefer `require` with `--require-as-include` in most cases.

```fennel
(include :my.embedded.module)
```

### `assert-repl`

A macro that acts like `assert`, but when its condition is falsey it opens a REPL with access to in-scope locals instead of immediately raising an error. Useful in development, not ahead-of-time builds.

```fennel
(assert-repl (transform helper value) "could not transform")
```

#### Recovering from failed assertions

If an assertion fails and enters the REPL, use the `,return EXPRESSION` command to replace the failed condition's value and resume execution. Returning `false` or `nil` triggers the normal assertion failure; only a single value can be returned this way.

```text
,return :recovered-value
```

## Macros

Macros are compile-time functions that transform Fennel forms into other forms. They are scoped to the current compiler scope and do not exist at runtime, so they cannot be exported like functions. Use the macro guide and compiler environment when writing them.

### `import-macros` load macros from a separate module

A macro that loads a module at compile time and binds its exported functions as local macros. Macro modules are searched as `.fnl` or `.fnlm` files, and bindings can select individual macros or bind the whole module.

```fennel
(import-macros {: when2} :my-macros)
(mine.when2 (= 3 (+ 2 a))
  (print "yes"))
```

### Macro module searching

Fennel searches `fennel.macro-path` for macro modules by default. You can add a custom searcher to `fennel.macro-searchers` that returns a loader function (and optional filename) for module names not found on disk, such as modules stored in an archive.

```fennel
(local fennel (require :fennel))
(table.insert fennel.macro-searchers
  (fn [module-name]
    nil))
```

### `macros` define several macros

Defines a table of macros in the current scope. Macro bodies run in the compiler environment and cannot access surrounding runtime locals; use `import-macros` for reusable macro modules.

```fennel
(macros {:my-max (fn [x y]
                   `(let [x# ,x y# ,y]
                      (if (< x# y#) y# x#)))})
(my-max 10 20) ; => 20
```

### `macro` define a single macro

Defines one macro using syntax similar to `fn`. It is equivalent to defining a single entry with `macros`.

```fennel
(macro my-max [x y]
  `(let [x# ,x y# ,y]
     (if (< x# y#) y# x#)))
```

### `macrodebug` print the expansion of a macro

A macro that repeatedly expands top-level macros in its argument and prints the resulting form at compile time. The output may need reformatting for readability.

```fennel
(macrodebug (-> abc (+ 99) (< 0)))
```

### Macro gotchas

Macros should avoid evaluating arguments more than once and must prevent accidental symbol capture by using auto-gensym `#` suffixes for identifiers bound inside syntax quotes. Macros run in their own compiler environment and cannot call surrounding runtime functions; use `import-macros` for reusable code.

```fennel
(macros {:my-max (fn [x y]
                   `(let [x2# ,x y2# ,y]
                      (if (< x2# y2#) y2# x2#)))})
```

### `eval-compiler`

A special form that evaluates a block of code at compile time with access to compiler scope. It is more powerful than macros and should be used only when macros are insufficient.

```fennel
(eval-compiler
  (each [name (pairs _G)]
    (print name)))
```

### Compiler Environment

Inside `eval-compiler`, `macros`, macro definitions, and `import-macros` modules, compiler-scope helpers such as `list`, `sym`, `gensym`, `list?`, `sym?`, `table?`, `sequence?`, `varg?`, `multi-sym?`, `comment?`, `view`, `assert-compile`, `unpack`, and `pack` are available. Macros additionally have `in-scope?` and `macroexpand`.

### Note: Compile-time List implementation

Lists and symbols are compile-time concepts implemented as tables with distinguishing metatables; they do not exist at runtime. Use `tostring` to get a symbol's name.

### Sandboxing

Compiler-scope code normally can only print and open files for reading under the current directory through `io.open`; the rest of `io` and all of `os` are unavailable. Pass `{:compiler-env _G}` to the compiler API or `--no-compiler-sandbox` to disable these restrictions. The sandbox is not a security boundary for untrusted code.

## lua Escape Hatch

The `lua` special form emits raw Lua code from a string, either as a statement or as an expression when passed a second argument. Lua locals must use their mangled names; use this only in exceptional cases.

```fennel
(fn find [tbl pred]
  (each [key val (pairs tbl)]
    (when (pred val)
      (lua "return key"))))
```

## Deprecated Forms

The `#` reader form is a deprecated alias for `length`, and `~=` is a deprecated alias for `not=`, kept only for compatibility. The forms below are also deprecated and should be avoided in new code.

### `require-macros` load macros with less flexibility

A deprecated predecessor to `import-macros` that imports all macros from a module without explicitly naming the identifiers introduced into scope.

```fennel
(require-macros :my-macros)
```

### `pick-args` create a function of fixed arity

A deprecated macro like `pick-values` that takes an integer `n` and a function, returning a new function that applies exactly `n` arguments to it.

```fennel
((pick-args 2 +) 1 2) ; => 3
```

### `global` set global variable

A deprecated form that sets or introduces a global and marks it as allowed. Prefer accessing `_G` explicitly for clarity.

```fennel
(global prettyprint (fn [x] (print (fennel.view x))))
```

### Rest destructuring metamethod

The deprecated `__fennelrest` metamethod lets custom table-based data structures control how `&` rest destructuring captures the remainder of a table. It will be removed in a future version.

```fennel
(local t [1 2 3 4])
(let [[a b & c] t]
  c) ; => [3 4]
```
