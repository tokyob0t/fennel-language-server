# unused-definition
## What it does
Marks bindings that aren't read. Completely overwriting a value doesn't count

as reading it. A variable that starts or ends with an `_` will not trigger this

lint. Use this to suppress the lint.


## Why is this bad?
Unused definitions can lead to bugs and make code harder to understand. Either

remove the binding, or add an `_` to the variable name.


## Example
```fennel

(var value 100)

(set value 10)

```

Instead, use the value, remove it, or add `_` to the variable name.

```fennel

(var value 100)

(set value 10)

;; use the value

(print value)

```


## Known limitations
Fennel's pattern matching macros also check for leading `_` in symbols.

This means that adding `_` can change the semantics of the code. In this

situation, the user needs to add the `_` to the **end** of the symbol

to disable only the lint, without changing the pattern's meaning.

Only use a trailing underscore when it's required to prevent code from

changing meaning.

```fennel

;; Original. Works, but `b` is flagged by the lint

(match [10 nil]

  [a b] (print a "unintended")

  _ (print "we want this one")) ;; Prints this one!


;; Suppressing lint normally causes problems

(match [10 nil]

  [a _b] (print a "unintended") ;; Uh oh, we're printing "unintended" now!

  _ (print "we want this one"))


;; Solution! Underscore at the end

(match [10 nil]

  [a b_] (print a "unintended")

  _ (print "we want this one")) ;; Prints the right one

```


Think of the trailing underscore as the fourth possible sigil:

`?identifier` - must be used, and can be `nil`

`identifier` - must be used, and should be non-`nil`

`_identifier` - may be unused, and can be `nil`

`identifer_` - may be unused, but should be non-`nil`


# unknown-module-field
## What it does
Looks for module fields that can't be statically determined to exist. This only

triggers if the module is found, but there's no definition of the field inside

of the module.


## Why is this bad?
This is probably a typo, or a missing function in the module.

## Example
```fennel

;;; in `a.fnl`

{: print}


;;; in `b.fnl`

(local a (require :a))

(a.printtt 100)

```

Instead, use:

```fennel

;;; in `b.fnl`

(local a (require :a))

(a.print 100) ; typo fixed

```


## Known limitations
Fennel-ls doesn't have a full type system, so we're not able to check every

multisym statically, but as a heuristic, usually modules are able to be

evaluated statically. Modules that are written into with `set` or `tset`

are skipped, because those assignments can't be followed. If you have a

module that can't be figured out, please let us know on the bug tracker.


# unnecessary-method
## What it does
Checks for unnecessary uses of the `:` method call syntax when a simple multisym

would work.


## Why is this bad?
Using the method call syntax unnecessarily adds complexity and can make code

harder to understand.


## Example
```fennel

(: alien :shoot-laser {:x 10 :y 20})

```


Instead, use:

```fennel

(alien:shoot-laser {:x 10 :y 20})

```


# unnecessary-tset
## What it does
Identifies unnecessary uses of `tset` when a `set` with a multisym would be clearer.

## Why is this bad?
Using `tset` makes the code more verbose and harder to read when a simpler

alternative exists.


## Example
```fennel

(tset alien :health 1337)

```


Instead, use:

```fennel

(set alien.health 1337)

```


# unnecessary-unary
## What it does
Warns about unnecessary `do` or `values` forms that only contain a single expression.

## Why is this bad?
Extra forms that don't do anything add syntactic noise.

## Example
```fennel

(do (print "hello"))


(values (+ 1 2))

```


Instead, use:

```fennel

(print "hello")


(+ 1 2)

```


# empty-do
## What it does
Warns about `do` with no body.

## Why is this bad?
Using `do` with no body has no effect.

## Example
```fennel

(do)

```


Instead, use:

```fennel

;; nothing

```


# redundant-do
## What it does
Identifies redundant `do` blocks within implicit do forms like `fn`, `let`, etc.

## Why is this bad?
Redundant `do` blocks add unnecessary nesting and make code harder to read.

## Example
```fennel

(fn [] (do

  (print "first")

  (print "second")))

```


Instead, use:

```fennel

(fn []

  (print "first")

  (print "second"))

```


# bad-unpack
## What it does
Warns when `unpack` or `table.unpack` is used with operators that aren't

variadic at runtime.


## Why is this bad?
Fennel operators like `+`, `*`, etc. look like they should work with `unpack`,

but they don't actually accept a variable number of arguments at runtime.


## Example
```fennel

(+ 1 (unpack [2 3 4]))  ; Only adds 1 and 2

(.. (unpack ["a" "b" "c"]))  ; Only concatenates "a"

```


Instead, use:

```fennel

;; For concatenation:

(table.concat ["a" "b" "c"])


;; For other operators, use a loop:

(accumulate [sum 0 _ n (ipairs [1 2 3 4])]

  (+ sum n))

```


# var-never-set
## What it does
Identifies variables declared with `var` that are never modified with `set`.

## Why is this bad?
If a `var` is never modified, it should be declared with `local` or `let` instead

for clarity.


## Example
```fennel

(var x 10)

(print x)

```


Instead, use:

```fennel

(let [x 10]

  (print x))

```


# op-with-no-arguments
## What it does
Warns when an operator is called with no arguments, which can be replaced with

an identity value.


## Why is this bad?
Calling operators with no arguments is less clear than using the identity value

directly.


## Example
```fennel

(+)  ; Returns 0

(*)  ; Returns 1

(..)  ; Returns ""

```


Instead, use:

```fennel

0

1

""

```


## Known limitations
This lint isn't actually very useful.

# no-decreasing-comparison (off by default)
## What it does
Suggests using increasing comparison operators (`<`, `<=`) instead of decreasing ones (`>`, `>=`).

## Why is this bad?
Consistency in comparison direction makes code more readable and maintainable,

especially in languages with lisp syntax. You can think of `<` as a function that

tests if the arguments are in sorted order.


## Example
```fennel

(> a b)

(>= x y z)

```


Instead, use:

```fennel

(< b a)

(<= z y x)

```


# match-should-case
## What it does
Suggests using `case` instead of `match` when the meaning would not be altered.

## Why is this bad?
The `match` macro's meaning depends on the local variables in scope. When a

`match` call doesn't use the local variables, it can be replaced with the

`case` form.


## Example
```fennel

(match value

  10 "ten"

  20 "twenty"

  _ "other")

```


Instead, use:

```fennel

(case value

  10 "ten"

  20 "twenty"

  _ "other")

```


# inline-unpack
## What it does
Warns when multiple values from `values` or `unpack` are used in a non-final

position of a function call, where only the first value will be used.


## Why is this bad?
In Fennel (and Lua), multiple values are only preserved when they appear in the

final position of a function call. Using them elsewhere results in only the

first value being used. This is likely not what was intended, since the use of

`values` or `unpack` seems to imply that the code is interested in handling

multivals instead of discarding them.


## Example
```fennel

(print (values 1 2 3) 4)  ; confusingly prints "1   4"

```


Instead, use:

```fennel

;; Try putting the multival at the end:

(print 4 (values 1 2 3))


;; Try writing the logic out manually instead of using multival

(let [(a b c) (values 1 2 3)]

  (print a b c 4)

```


## Known limitations
It doesn't make sense to flag *all* places where a multival is discarded, because

discarding extra values is common in Lua. For example, in the standard library

of Lua, `string.gsub` and `require` actually return two results, even though

most of the time, only the first one is what's wanted.


This lint specifically flags discarding multivals from `values` and `unpack`,

instead of flagging all discards, because these forms indicate that the user

*intends* for something to happen with multivals.


You find more information about Lua's multivals in [Benaiah's excellent post explaining Lua's multivals](https://benaiah.me/posts/everything-you-didnt-want-to-know-about-lua-multivals),

or by searching the word "adjust" in the [Lua Manual](https://www.lua.org/manual/5.4/manual.html#3.4.12).


# operator-values
## What it does
Check for use of multivalues in operators that don't support them.

## Why is this bad?
Operators in Fennel support a fixed number of operands that must

be known at compile-time. Passing `...` or `values` to an operator

will cause everything but the first to be ignored.


## Example
```fennel

(fn extract-values [...]

  (print (. mytbl ...)))

```


Instead, use a function or loop when the number of operands is unknown.


# empty-let
## What it does
Warns about `(let [] ...)` that should be `(do ...)`.

## Why is this bad?
Using `let` with no bindings is unnecessarily verbose when `do` serves the same purpose more clearly.

## Example
```fennel

(let []

  (print "hello")

  (print "world"))

```


Instead, use:

```fennel

(do

  (print "hello")

  (print "world"))

```


# not-enough-arguments (off by default)
## What it does
Checks if function calls have enough number of arguments based on the function's signature.

## Why is this bad?
Calling functions without all the arguments fills in the extra arguments with `nil` which

can cause unexpected behavior. This lint helps catch these issues early.


## Example
```fennel

(string.sub "hello")  ; missing required arguments

```


Instead, use:

```fennel

(string.sub "hello" 1)  ; provide all required arguments

```


## Known limitations
This lint is disabled by default because it can produce false positives.

It assumes that all optional arguments are reliably annotated with a ? sigil,

and any other arguments can be assumed to be required. This is reasonably

accurate if the code follows Fennel conventions. Also this lint is very new and

may have issues, so I'd like to let people try it on their own terms before

enabling it by default.


# too-many-arguments
## What it does
Checks if function calls have the correct number of arguments based on the function's signature.

## Why is this bad?
Calling functions with the wrong number of arguments can lead to runtime errors

or unexpected behavior. This lint helps catch these issues early.


## Example
```fennel

(string.sub "hello" 1 2 3) ; too many arguments


(assert (< x y)

        (.. "x="

            (tostring x)) ; mismatched parens can cause too many arguments to a function

            " is less than y="

            (tostring y))

```


Instead, use:

```fennel

(string.sub "hello" 1 2) ; remove extra arguments


(assert (< x y)

        (.. "x="

            (tostring x)

            " is less than y="

            (tostring y))) ; fixed parens

```


# duplicate-table-keys
## What it does
Detects when the same key appears multiple times in a table literal.

## Why is this bad?
Duplicate keys in a table are usually a mistake and the later value will

overwrite the earlier one, which can lead to bugs.


## Example
```fennel

{:name "Alice"

 :age 25

 :name "Bob"}  ; "Alice" gets overwritten by "Bob"

```


Instead, use:

```fennel

{:name "Bob"

 :age 25}

```


# zero-indexed (off by default)
## What it does
Checks for accidentally treating tables as zero-indexed.

## Why is this bad?
For new Fennel learners, this is a common mistake.

## Example
```fennel

(print (. inputs 0))

```


# legacy-multival (off by default)
## What it does
Detects usage of legacy (paren) multival destructuring.

## Why is this bad?
It's more consistent to use table destructuring.

## Example
```fennel
(let [input "whatever"
      (v1 v2) (input:match "([aeiou]).*([aeiou])")]
  (print :vowels v1 v2))
```

Instead, use:
```fennel
(let [input "whatever"
      [v1 v2] [(input:match "([aeiou]).*([aeiou])")]]
  (print :vowels v1 v2))
```

# legacy-multival-case (off by default)
## What it does
Detects usage of legacy (paren) multival destructuring in pattern match.

## Why is this bad?
It's more consistent to use table destructuring.

## Example
```fennel
(case (input:match "([aeiou]).*([aeiou])")
  (v1 v2) (print "Two vowels:" v1 v2)
  _ (print "Less than two"))
```

Instead, use:
(case [(input:match "([aeiou]).*([aeiou])")]
  [v1 v2] (print "Two vowels:" v1 v2)
  _ (print "Less than two"))


# invalid-flsproject-settings
## What it does
Checks if the `.flsproject.json` configuration file's settings are valid.

## Why is this bad?
Invalid settings in `.flsproject.json` won't configure fennel-ls.

## Example
```json

{

  "fennel-macro-path": "macros/?.mfnl"

}

```

Instead, use:

```json

{

  "macro-path": "macros/?.mfnl"

}

```


# nested-associative-operator
## What it does
Identifies forms that could be written in a flatter way, like `(and foo (and bar baz))`.

## Why is this bad?
Collapsing nested forms reduces unnecessary nesting and makes code more readable and idiomatic.

## Example
```fennel

(and foo bar (and baz buzz) xyz)

(+ a (+ b c) d)

(or x (or y z))

```


Instead, use:

```fennel

;; Flattened forms:

(and foo bar baz buzz xyz)

(+ a b c d)

(or x y z)

```


# deprecated-special
## What it does
Marks special forms and functions that Fennel or Lua have deprecated.

## Why is this bad?
Deprecated forms are kept for compatibility and may be removed. The newer equivalent is clearer and works across Lua versions.

## Example
```fennel

(var x 1)

(set-forcibly! x 10)

```


Instead, use:

```fennel

(var x 1)

(set x 10)

```


