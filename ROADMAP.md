# Roadmap

Feature backlog for this fork. The goal is a language server that feels complete
against what editors now expect from an LSP, while staying close enough to
upstream that most of it can be sent back as `[PATCH]`es.

## Ground rules

* This fork has **diverged from upstream** `fennel-ls`; `main` is its
  integration branch, not a read-only mirror. Upstream is kept as the
  `upstream` remote and fetched for review:
  ```sh
  git fetch upstream
  git log --oneline main..upstream/main
  ```
  When upstream has changes, review and integrate them deliberately; do not
  fast-forward over the fork's history.
* Day-to-day work happens on a branch, then a PR. Repository metadata (issue
  and PR templates) may be committed directly when that is explicitly
  requested.
* One feature per branch, one branch per PR. No mixed PRs.
* If a feature is general enough for upstream, it gets prepared as a patch
  series. Fork-only work stays on the fork.

## Workflow

**Branches** — `<type>/<short-slug>`, matching the commit type:

```
feat/workspace-symbols
fix/stale-macro-code
perf/analyzer-search-cache
docs/lints-code-description
build/release-binaries
```

**Commits** — [Conventional Commits](https://www.conventionalcommits.org/), one
logical change per commit, imperative mood, scoped with the module touched:

```
feat(lsp): add workspace/symbol provider
fix(analyzer): invalidate macro cache when requires change
perf(analyzer): memoize search results per compilation unit
docs(lints): link diagnostics to lint documentation
test(completion): cover require path completion
```

**PR titles** — same format as the commit. Body should state: what the user can
now do that they could not before, how to try it, and which upstream ticket it
closes (if any).

**Definition of done** for every PR:

- [ ] `make test` green (and `make LUA=lua5.4 test` if the change is
      Lua-version sensitive)
- [ ] `make selflint` clean
- [ ] new tests for new behaviour
- [ ] `changelog.md` entry under `### Changes` / `### Features`
- [ ] docs updated when a lint, config key, or CLI flag is added

---

## Baseline

Upstream `107fd29` (2026-10-19), 223 commits ahead of the 2025-02-15 snapshot.
`make test` → 111 tests / 712 assertions, green.

What exists today, so we do not re-plan it: completion, hover, signature help,
goto-definition, documentHighlight, references (local scope), documentSymbol,
rename (local symbols), code actions (lint fixes + expand macro), pull
diagnostics, `--fix`, `--config`, plugin lints, 24 lints, docsets,
`documentColor`, inlay hints, and opt-in `fnlfmt` formatting.

## Status

Completed: **F1.1**, **F1.2**, **F1.3**, **F1.4**, **F1.6**, **F1.7**, **F1.8**,
**F2.1**, **F2.2**, **F2.3**, **F2.4**, **F2.5**, **F2.7**, **F2.8**, **F3.6**,
**F3.10**, **F4.1**, **F4.2**, **F4.3**, **F4.4**, **F4.5**, **F4.6**, **F4.7**,
**F4.8**, **F4.9**, **F4.10**, **F5.1**, **F5.5**.

Partial: **F1.5** — `documentColor` covers the LÖVE color setters only.
**F5.2** — `.flsproject.json` is discovered with a generated JSON Schema; XDG
and parent-directory discovery are not. **F5.4** — tag-driven releases publish a portable tarball and checksum;
the per-OS matrix and native binaries are not done.

Completed beyond the roadmap: the cross-file workspace index, dynamic file
watcher registration, `workspace/didRenameFiles` invalidation, document links
for `require` modules, configurable `package-path` support for Lua modules,
hierarchical module completions, macro hover, macro completions, macro signature help,
destructuring key completions, project-local docset discovery, the committed
lint reference, CI, branch protection, and the release pipeline. See
`changelog.md` for details.

---

## Phase 1 — Protocol surface

The gaps a user notices in the first ten minutes. Cheap individually, and the
first two are prerequisites for phases 2 and 3.

| ID | Feature | Value | Size | Depends |
|----|---------|-------|------|---------|
| F1.1 | `feat(lsp): workspace/symbol` | Jump to any definition in the project, not just the open buffer | L | — |
| F1.2 | `feat(analyzer): cross-file symbol index` | Shared index backing F1.1, F1.3, F1.4 | L | — |
| F1.3 | `feat(lsp): project-wide references` | "Find all references" currently stops at the file boundary | M | F1.2 |
| F1.4 | `feat(lsp): rename module fields` | Rename `.field` across files; the main remaining rename gap | M | F1.2 |
| F1.5 | `feat(lsp): documentColor` | `(love.graphics.setColor 1 0.5 0.2)` shows a swatch, editable in place | S | — |
| F1.6 | `feat(lsp): inlay hints` | Render arglist names at call sites: `(insert t k░v)` — positional APIs become readable | M | — |
| F1.7 | `feat(lsp): formatting via fnlfmt` | Opt-in `documentFormattingProvider` delegating to `fnlfmt` when on `$PATH` | S | — |
| F1.8 | `feat(lsp): workspace/diagnostic` | Whole-project pull diagnostics for CI-style checks | M | F1.2 |

**Design notes**

*F1.2* — the index must be invalidated on `didSave`, on `didChangeWatchedFiles`,
and on `require` graph changes. Cache aggressively; a warm index should make
F1.1 instantaneous and must not slow down `didChange`. Measure before merging
(docs/lints.md is 800 lines; large projects will be worse).

*F1.6* — inlay hints are the highest-leverage item in this phase for a Lisp.
Arg names are already in `fnl/arglist` metadata for functions, macros, and
docsets. Do **not** invent hints from destructuring patterns; skip when the
arglist is unknown, and respect the client's `range` request so partial edits
stay cheap.

*F1.7* — `formatter.fnl` explicitly states fennel-ls does not format user code.
Keep that boundary: shell out, never reimplement. The feature must be off unless
enabled in `.flsproject.json`, and must fail silently when the binary is absent.

---

## Phase 2 — Analysis core

Correctness and inference depth. This is where the real cost is, and where most
of the user-visible ceiling comes from.

| ID | Feature | Value | Size | Depends |
|----|---------|-------|------|---------|
| F2.1 | `perf(analyzer): search cache` | Repeated searches over the same file are the main latency source | M | — |
| F2.2 | `fix(analyzer): search depth limit` | Pathological macro expansions currently rely on luck | S | F2.1 |
| F2.3 | `feat(analyzer): search into calls` | Return values through function calls → better hovers, completions, pcall analysis | L | F2.1 |
| F2.4 | `feat(analyzer): metatable / __index awareness` | Follow `setmetatable` inheritance for dot-completion and goto-definition | M | F2.1 |
| F2.5 | `feat(analyzer): local mutation via set/tset` | Definition tracking for `(set t.k v)` / `(tset t k v)` | S | — |
| F2.6 | `fix(analyzer): stale macro code` | [#85](https://todo.sr.ht/~xerool/fennel-ls/85) — macros from a changed module go stale | M | — |
| F2.7 | `fix(analyzer): unknown-field for M. modules` | [#96](https://todo.sr.ht/~xerool/fennel-ls/96) — false positives on `M.field` tables | S | — |
| F2.8 | `fix(analyzer): macro expansion budget` | [#70](https://todo.sr.ht/~xerool/fennel-ls/70) — infinite macro loop is a DoS for the editor | S | — |
| F2.9 | `feat(analyzer): compiler env configuration` | [#82](https://todo.sr.ht/~xerool/fennel-ls/82) — unblocks hotpot/aniseed style setups | M | — |

**Design notes**

*F2.1/F2.2* — the upstream TODO calls for "search caching" and a depth limit
because macro expansion can recurse without bound. Implement the budget as a
step counter in `analyzer.search` with a configurable ceiling, then make the
cache keyed on `(file.uri, ast-node, scope)` and dropped wholesale when the file
is recompiled. No cross-file invalidation until F1.2 lands.

*F2.3* — this is the single largest capability lift in the plan: it turns
"unknown return value" into real types for chained calls, and it is the
prerequisite for lints about discarded results (F3.5) and for pcall hover (F4.6).

---

## Phase 3 — Diagnostics

Lints that catch real bugs, plus the machinery to make lints tolerable in a
legacy codebase.

| ID | Feature | Value | Size | Depends |
|----|---------|-------|------|---------|
| F3.1 | `feat(lint): per-line suppression` | [#84](https://todo.sr.ht/~xerool/fennel-ls/84) — `;; fennel-ls: ignore unused-definition` next to the offending line | M | — |
| F3.2 | `feat(lint): macro arity checking` | [#94](https://todo.sr.ht/~xerool/fennel-ls/94) — extend too-many/not-enough-arguments to macros | M | — |
| F3.3 | `feat(lint): arity for builtins` | Same checks against stdlib and docsets, not just user functions | S | F3.2 |
| F3.4 | `feat(lint): unused optional arguments` | Warn when `?foo` is declared but no call site ever passes it | M | F2.3 |
| F3.5 | `feat(lint): discarded pcall results` | `(pcall f)` ignoring the status is almost always a bug | S | F2.3 |
| F3.6 | `feat(lint): deprecated specials and macros` | `(set-forcibly!)`, legacy `unpack`, etc. | S | — |
| F3.7 | `feat(lint): dead code after terminal form` | Forms after an unconditional `error`/`return` in a body | M | — |
| F3.8 | `feat(lint): Lua-version gating` | [#66](https://todo.sr.ht/~xerool/fennel-ls/66), [#95](https://todo.sr.ht/~xerool/fennel-ls/95) — no `bit` ops on 5.1, no 5.5-only forms on 5.4 | M | — |
| F3.9 | `feat(code-action): action framework` | [#64](https://todo.sr.ht/~xerool/fennel-ls/64) — non-quickfix actions: insert missing args, rewrite `do` as `let`, expand all macros | L | — |
| F3.10 | `docs(lints): link diagnostics to docs` | [#47](https://todo.sr.ht/~xerool/fennel-ls/47) — `codeDescription.href` pointing at `docs/lints.md` | S | — |
| F3.11 | `feat(code-action): import unknown symbol` | Offer a require for an unknown top-level identifier | M | F1.2 |

**Design notes**

*F3.1* — syntax choice matters more than the implementation: comments must be
valid Fennel, must not break formatting, and should support both `next-line` and
`this-line`. Propose `;; fennel-ls: ignore <lint-name>` on the preceding line
and settle it in the PR before writing code.

*F3.8* — requires threading the configured Lua version into lint registration.
Do it once for all version-dependent lints rather than per-lint conditionals.

---

## Phase 4 — Completions and hovers

Ergonomics. Individually small, collectively what makes the server feel
finished.

| ID | Feature | Value | Size | Depends |
|----|---------|-------|------|---------|
| F4.1 | `feat(completion): require path completion` | Complete `(require :` against the project's own modules — the most requested missing completion | M | — |
| F4.2 | `feat(completion): string field completion` | `(. obj :` and `(: "foo" :` | S | — |
| F4.3 | `feat(completion): metatable __index fields` | Completion through inheritance | S | F2.4 |
| F4.4 | `feat(completion): scope-correct visibility` | Stop suggesting bindings declared after the cursor | M | — |
| F4.5 | `feat(completion): snippets and λ` | [#38](https://todo.sr.ht/~xerool/fennel-ls/38) — expand `λ`/`fn` skeletons with placeholders | S | — |
| F4.6 | `feat(hover): table values, not AST` | Show `{:a 1 :b 2}` instead of the raw node, with a one-line summary | M | — |
| F4.7 | `feat(hover): pcall return values` | [#79](https://todo.sr.ht/~xerool/fennel-ls/79) — hover `(pcall f)` shows `ok, ...` | S | F2.3 |
| F4.8 | `feat(docsets): return value docs` | [#76](https://todo.sr.ht/~xerool/fennel-ls/76) — return-value metadata from docsets flows into hover, completion, and assigned local bindings | M | — |
| F4.9 | `feat(completion): auto-import modules` | Completing a module name inserts `(local mod (require :mod))` at the top of the file | M | — |
| F4.10 | `feat(completion): auto-import macros` | Completing a macro name inserts `(import-macros {: macro} :mod)` at the top or merges it into an existing map; exports are cached and refreshed on change | M | — |

**Design notes**

*F4.8* — extend docset bindings with optional return-value metadata and carry
it through `analyzer.search` so it appears in hover/completion and in the
inferred value of locals assigned from the call. Keep this scoped to
docset-provided returns; full type inference/annotations remains a non-goal
until a design exists.

---

## Phase 5 — Operations and distribution

| ID | Feature | Value | Size | Depends |
|----|---------|-------|------|---------|
| F5.1 | `feat(cli): friendly errors` | [#72](https://todo.sr.ht/~xerool/fennel-ls/72) — actionable messages instead of stack traces | S | — |
| F5.2 | `feat(config): alternative config discovery` | [#80](https://todo.sr.ht/~xerool/fennel-ls/80) — `.fennel-ls.fnl`, XDG, parent-directory walk | M | — |
| F5.3 | `feat(lsp): portable async io` | [#78](https://todo.sr.ht/~xerool/fennel-ls/78) — finish the non-blocking read path without luaposix as a hard dependency | M | — |
| F5.4 | `build: release binaries` | GitHub Actions matrix (linux x86_64/aarch64, macOS arm64/x86_64, windows) attaching artifacts to releases | M | — |
| F5.5 | `docs: fork notes` | Document the mirror policy and patch workflow for this fork | S | — |

---

## Non-goals (for now)

* **Type inference / annotations.** Real demand, real cost, and it needs a
  design document before a single line. Revisit after phase 2; F2.3 is a
  prerequisite anyway.
* **Semantic tokens.** Editors with treesitter already highlight Fennel better
  than we could; the payoff is narrow and the maintenance cost is permanent.
* **A VSCode extension.** Separate repository; the LSP side (`F5.4` binaries)
  is the only thing this repo owes it.
* **Rewriting anything in another language.** See the fork policy: the value is
  in the Fennel compiler being reused, not in startup time.

---

## Upstream ticket map

| Ticket | Feature |
|--------|---------|
| #38 | F4.5 |
| #47 | F3.10 |
| #64 | F3.9 |
| #66 | F3.8 |
| #70 | F2.8 |
| #72 | F5.1 |
| #76 | F4.8 |
| #78 | F5.3 |
| #79 | F4.7 |
| #80 | F5.2 |
| #82 | F2.9 |
| #84 | F3.1 |
| #85 | F2.6 |
| #94 | F3.2 |
| #95 | F3.8 |
| #96 | F2.7 |
| #98 | F3.1 (related: trailing `_` hint) |
