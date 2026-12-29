# Changelog

### Features
* Docset bindings can declare return values and their fields with `:returns`,
  so locals assigned from docset calls get hover documentation, field
  completion, and chained return metadata; docset examples document the format
* Project configuration is JSON-only in `.flsproject.json`, with a generated
  JSON Schema published at `docs/flsproject.schema.json` (use `$schema` for
  editor validation and completion), a local example, and precise JSON
  diagnostic ranges for invalid settings
* `textDocument/documentSymbol` reports the whole form that defines each symbol
  and nests definitions inside their parent, so breadcrumbs such as
  `nvim-navic` follow the cursor through function bodies
* `workspace/symbol` lists top-level definitions and module fields from every
  Fennel file in the project, backed by a lazily rebuilt cross-file index
* `textDocument/references` follows definitions across files, including module
  fields accessed through `require`
* Renaming a module field updates its definition and every `module.field`
  usage across the project
* `workspace/diagnostic` reports lint and compile diagnostics for every Fennel
  file in the project
* File watchers are registered dynamically so the workspace index refreshes
  when files change outside the editor
* Inlay hints also cover `(: obj :method ...)` calls, skipping the receiver and
  method name
* `textDocument/documentLink` makes the module string in `(require :mod)`
  clickable and opens the module file
* `workspace/didRenameFiles` invalidates the index and module caches when
  files are moved outside the editor
* `require` resolves and completes Lua modules through a configurable
  `package-path` (defaulting to Lua's `package.path`), with hierarchical
  folder/file completions and file-preview documentation
* Completing a module name offers an auto-import: `(local mod (require :mod))`
  is inserted at the top of the file (disable with `:auto-import false`)
* Completing a macro name exported by a `macro-path` module inserts
  `(import-macros {: macro} :module)`, merging into an existing map for the
  same module when possible; macro exports are cached and refreshed when the
  module changes
* Project-local docsets in `<workspace>/.fennel-ls/docsets/` are discovered and
  enabled automatically (`.lua` or `.fnl`)

### Changes
* Fennel code blocks in hover results, lint documentation, and docs now use the
  `fennel` Markdown language identifier instead of `fnl`, so editors highlight
  them correctly
* Legacy `.flsproject.fnl` and `flsproject.fnl` configurations are no longer
  loaded; when no `.flsproject.json` exists, startup warns the user to migrate
  (the old non-dot `flsproject.json` is also ignored). `--config` now expects
  JSON
* Signature help tracks the active argument when the cursor is on a literal or
  whitespace, not only when it is on a symbol
* Signature help never reports an out-of-range `activeParameter`: signatures
  without parameters omit it, and extra arguments clamp to the last parameter

### Bug Fixes
* The server no longer crashes when a client replies to a request with
  `result: null`, rejects a request, or sends an unexpected message; malformed
  messages now get an `InvalidRequest` error response
* Completing a field after `.` or `:` returns only the fields of the accessed
  table, instead of unrelated globals, specials, and bindings
* Plain identifiers no longer suggest nested table field paths; fields are
  completed only after `.` or `:`

## 0.3.0 / 2026-12-10

### Features
* `require` completes module names from the project's `fennel-path`
* Completion hides locals that are declared after the cursor
* Hover over a table literal shows its rendered value, resolving symbols in it
* Inlay hints show argument names at call sites from `fnl/arglist` metadata
* Return values resolve through `if`/`when`/`case`, `and`/`or`, and nested calls
* `setmetatable` `__index` chains are followed by hover, completion, and
  goto-definition
* `pcall` results resolve their success values: `(local (ok v) (pcall f))`
  hovers `v` as the return value of `f`

### Changes
* Analyzer searches are cached per file and invalidated when the file is
  recompiled

## 0.2.6 / 2026-12-09

### Features
* Track fields assigned with `(set t.k v)` and `(tset t :k v)`, so hover,
  goto-definition, and completion follow `t.k`
* Lint diagnostics link to their entry in `docs/lints.md` via
  `codeDescription.href`
* New lint `deprecated-special` for `(set-forcibly!)` and other deprecated forms
* Complete fields inside the string of `(. obj :|)` and `(: obj :|)`, including
  string methods for `(: "foo" :|)`
* `fn`, `λ`, and `lambda` complete to a snippet with placeholders when the
  client supports `snippetSupport`
* `documentColor` and `colorPresentation` expose the numeric arguments of
  `(love.graphics.setColor ...)` and `setBackgroundColor` as editable swatches
* Opt-in `documentFormatting` delegates to `fnlfmt`, enabled with `:fnlfmt` in
  `flsproject.fnl`

### Changes
* Project configuration can live in `.flsproject.fnl`; `flsproject.fnl` is
  still supported, and the dotfile wins when both exist
* CLI errors are actionable: unknown options, a missing `--config` value, an
  empty `--lint`/`--fix` file list, and unreadable files print `fennel-ls: ...`
  instead of a traceback
* `analyzer.search` stops after a fixed number of steps instead of looping
  forever on self-referential definitions; the budget is configurable with
  `:search-step-limit` (`-1` disables it)
* Documented the fork's upstream-sync, release, and patch workflow in
  `docs/fork.md`

## 0.2.5 / 2026-12-06

### Bug Fixes
* `unknown-module-field` no longer reports fields that are written into with
  `set` or `tset`: those tables have an open field set and can't be checked
* Hover shows the signature and docstring of an imported macro while the call is
  still incomplete, instead of going blank until the macro expands
* Completion items for macros resolve their signature and docstring, and
  signature help works while calling a macro
* Completing a macro key in `(import-macros {: |} :mod)` resolves the macro's
  signature and docstring even though the import isn't bound yet

### Changes
* Lint reference documentation (`docs/lints.md`) is now generated and committed,
  so links to it resolve when browsing the repository
* Updated to fennel 1.6.1
* Updated to dkjson 2.9
* Optionally depends on non-blocking read, by having at least one of the following:
  * luaposix
  * bash (the shell, not a lua module)
* New lint `operator-values` for detecting multivals where they aren't supported

### Features
* Completion of destructuring keys: `(local {: |} (require :mod))` suggests
  the fields exported by `mod`, including macro modules named by `import-macros`
* Completion of macros from `(import-macros m :mod)`: `(m.|)` suggests the
  module's macros as `m.macro-name`
* Tagged releases build `fennel-ls-<version>.tar.gz` with the executable,
  documentation, and a SHA-256 checksum, and publish it on GitHub Releases
* Lua 5.5 documentation
* Much more responsive:
  * Linting is now lower priority than other requests
  * Intermediate edits are folded together to reduce computing lints on stale state
* Lints are slightly better organized (no more coroutine control flow)
* Add `--config` command-line argument to use a different config file
* Support loading linters from `:plugins`

## 0.2.4 / 2026-04-15

### Features
* "prepareRename" spec is now supported -- slightly better rename flow
* module field checking enhanced

### Bug Fixes
* a field being explicitly set to `false` was counted as a "missing" field, and it no longer is
* signature of assert adjusted to not warn when using undocumented 3+ arguments

### Unchanged
* Still no docs for Lua 5.5. The new manual has an indented bullet list,
  which unfortunately confuses my html->md ad-hoc converter.

## 0.2.3 / 2025-11-30

### Bug Fixes
* Diagnostics are now up to date, instead of being one change behind
* There was an issue with spaces in file paths
* There was an issue with file paths on Windows
* Signature help doesn't show up when calling non-functions

## 0.2.2 / 2025-10-25

### Features
* Add `documentSymbol` support, for jumping to symbols definitions in the current document
* Add `--fix` command-line argument to automatically apply lint fixes
* Add `:legacy-multival` and `legacy-multival-case` lints, disabled by default
* Code action "Expand macro" lets you see what a macro expands to
* Macro expansion is shown when hovering over a macro
* Added support for pull diagnostics, which should help with out of date lints
* Completions can complete missing variable names in binding contexts
    * For example, a completion of `hello-there` if the file contains `(local | 100) (print hello-there)` where `|` represents the cursor.
* New lint `empty-let` for replacing `(let [] ...)` with `(do ...)`
* New lint `duplicate-table-keys` for detecting duplicate keys (eg. `{:a 1 :a 2}`)
* New lint `too-many-arguments` for function calls that provide extra, useless arguments
* New lint `not-enough-arguments` for ensuring you don't accidentally implicitly pass nil
    * Disabled by default because it requires following fennel's optional argument naming conventions
* New lint `invalid-flsproject-settings` checks your `flsproject.fnl` file as you edit it
* Renamed lint `unnecessary-do-values` to `unnecessary-unary` and made it apply to many more forms
* New lint `nested-associative-operator` checks for nested operations that could be flattened (eg. `(+ 1 2 (+ 3 4) 5)`)
* New lint `zero-indexed` checks for `(. tbl 0)` operations.
    * Disabled by default because 0 *can* be a valid table key in some cases.

### Changes
* Updated to fennel 1.6.0
* Updated to dkjson 2.8

### Bug Fixes
* Completions no longer trigger unexpectedly in comments or strings
* When using --lint, diagnostics that don't have source info use ? as a line number instead of line 1
* lots of code simplification

## 0.2.1 / 2025-06-06

### Bug Fixes
* Fixed a path issue finding external docsets
* Fixed failing tests in 0.2.0

## 0.2.0 / 2025-06-03

### Features

* Signature help support.
* Provide human readable code actions titles.
* Add --help and --version command line flags.
* Support providing improved completion kinds to clients.
* Support highlighting references to the symbol under the cursor in the current file.
* Support loading external docsets from disk.
* Extract TIC-80 docs to external docset.
* Support `:lua-version` settings like `"lua5.4"` rather than requiring `"lua54"`.
* Support `"union"` in `:lua-version` for globals present in any Lua version.
* Support `"intersection"` in `:lua-version` for globals present in every Lua version.
* Show the kind of thing being completed better.
* Add lints for unnecessary `tset` and `do`.
* Add lint for replacing `match` with `case` when possible.
* Ignore unused locals if they end in underscore.
* Settings file: `flsproject.fnl`. Settings are now editor agnostic.
* Support better completions. The eglot client is no longer a special case.

### Changes

* Packaging scripts for nix and luarocks have been removed so they can be kept in downstream repositories.

### Bug Fixes
* (set (. x y) z) wasn't being analyzed properly.
* (local {: unknown-field} (require :module)) lint warns about the unknown field when accessed via destructuring.

## 0.1.3 / 2024-06-27

### Features
* Updated to fennel 1.5.0
* Better results when syntax errors are present
* Docs for each Lua version: 5.1 through 5.4
* Docs for TIC-80

### Changes
* --check is now --lint

### Bug Fixes
* Solved a case where there were duplicate completion candidates
* Special workaround for Eglot to be able to complete multisyms
    To be honest, this isn't even Eglot's fault; the LSP specification leaves it ambiguous
    [Eglot's issue](https://github.com/joaotavora/eglot/issues/402)
    [LSP's issue](https://github.com/microsoft/language-server-protocol/issues/648)
    [fennel-mode can't fix it on their end](https://git.sr.ht/~technomancy/fennel-mode/commit/188ee04e86792cd4bce75d52b9603cc833b63b48)

### Misc
* Switch json libraries from rxi/json.lua to dkjson
* Lots of refactoring and renaming things
* You can now build fennel-ls with no vendored dependencies if you want
* Building is more reproducible now! `tools/get-deps.fnl` will reproducibly get all the deps, instead of you needing to trust me
* faith updated to 0.2.0

## 0.1.2 / 2024-03-03

### Features
* Completions and docs for `coroutine`, `debug`, `io`, `math`, `os`, `string`, `table`, `utf8` and their fields.
* Global metadata can follow locals: With `(local p print)`, looking up `p` will show `print`'s information.
* New lint for erroneous calls to (values) that are in a position that would get truncated immediately.
* Upgrade to Fennel 1.4.2

### Bug Fixes
* `(-?> x)` and similar macros no longer give a warning (even in fennel 1.4.1 before my -?> patch landed)
* Fixed off-by-one when measuring the cursor position on a multisym. For example, `table|.insert` (where `|` is the cursor) will correctly give information about `table` instead of `insert`.
* Can give completions in the contexts "(let [x " and "(if ", which previously failed to compile.
* Fields added to a table via `(fn t.field [] ...)` now properly appear in completions
* `(include)` is now treated like `(require)`

### Misc
* Switched testing framework to faith
* Tests abstract out the filesystem
* Tests use the "|" character to mark the cursor, instead of manually specifying coordinates

## 0.1.1 / 2024-02-19

### Features
* Add [Nix(OS)](https://nixos.org) support
* Add LuaRocks build support
* Upgrade to Fennel 1.4.1, the first release of fennel that is compatible with fennel-ls without patches.
* Added a lint for operators with no arguments, such as (+)
* `textEdit` field is present in completions

### Bug Fixes
* Fix bug with renaming variables in method calls
* Lots of work to improve multival tracking
* --check gives a nonzero exit code when lints are found

## 0.1.0 / 2023-12-06

### Initial Features
* Completion: works across files, and works with table fields
* Hover: works across files, and works with table fields
* Go-To Definition: works across files, and works with table fields
* Go-To References: only same-file; lexical variables only
* Rename: only same-file; lexical variables only
* Diagnostics:
    * Compiler Errors
    * Unused Definitions
    * Unused Mutability with `var`
    * Unknown Module Field
    * Unnecessary `:` form
    * Unpack into operator

* Supports functions/values you define, and fennel builtins / macros
* Limited support for *some* of lua's builtins

### Info
* Uses bundled fennel 1.4.0-dev
* executes macro code in the macro sandbox
    * infinite loop macros will freeze fennel-ls
    * fennel-ls will have trouble working with macros that require disabled sandbox
* There was a security issue in previous versions of fennel-ls regarding macro sandboxing
