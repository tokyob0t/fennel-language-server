# fennel-language-server

A fork of [`fennel-ls`](https://git.sr.ht/~xerool/fennel-ls) that is diverging
from upstream. It provides intelligent editing features for Fennel files.

[This repository](https://github.com/tokyob0t/fennel-language-server) |
[Upstream `fennel-ls`](https://git.sr.ht/~xerool/fennel-ls) |
[Issues](https://github.com/tokyob0t/fennel-language-server/issues)

> **This fork is diverging from upstream.**
>
> Upstream `fennel-ls` remains the reference implementation. This repository
> maintains its own feature set, release pipeline, and repository policy, and
> does not aim to be a drop-in mirror. Report bugs and request features for this
> fork in [this repository's issue tracker](https://github.com/tokyob0t/fennel-language-server/issues),
> not upstream.
>
> The executable is still installed as `fennel-ls`, so existing editor
> configurations keep working. `fennel-language-server` is the project name.

## What this fork adds

- **Macro support** — hover documentation for imported macros before they
  expand, completion of macro modules and macro keys, and signature help for
  macro calls.
- **Completion** — hierarchical `require` completions for Fennel modules and
  Lua modules on a configurable `package-path`; destructuring keys from the
  value being destructured, including macro modules named by `import-macros`;
  `fn`/`λ` skeletons for clients with snippet support; and auto-imports for
  modules and macros.
- **Editor features** — `documentColor` and `colorPresentation` for
  `love.graphics.setColor` and `love.graphics.setBackgroundColor`, so colors
  can be edited in place; inlay hints name the arguments of a call from its
  `fnl/arglist` metadata, including method calls.
- **Project-wide features** — `workspace/symbol`, references across files,
  module-field rename, workspace diagnostics, and document links for `require`
  module strings, backed by a lazily rebuilt workspace index. File watchers and
  `workspace/didRenameFiles` keep the index fresh.
- **Project-local docsets** — docsets in `.fennel-ls/docsets/` are discovered
  and enabled automatically (`.lua` or `.fnl`), with no home-directory setup.
- **Docset return values** — docset bindings can describe returned values and
  their fields with `:returns`, so locals assigned from docset calls get hover
  docs, field completion, and chained return metadata.
- **Documentation** — the generated lint reference (`docs/lints.md`) is
  committed and checked in CI, so links resolve when browsing the repository.
- **Releases** — tagging a release runs the tests, builds the project, and
  publishes a portable tarball with a SHA-256 checksum on GitHub Releases.
- **CI and repository policy** — tests run on LuaJIT and Lua 5.1 through 5.4,
  `main` is protected, and changes land through pull requests.

Upstream is fetched and reviewed rather than merged blindly. See `ROADMAP.md`
for the feature backlog and the sync policy.

## Quick Links
* [Install](docs/installation.md)
* [Configuration](docs/manual.md)
* [Packaging](docs/packaging.md)
* [Writing your own lint](docs/linting.md)
* [Lint reference](docs/lints.md)
* [Fork notes](docs/fork.md)

For information about installing documentation data for 3rd-party libraries
like love2d or tic80 [see the wiki](https://dev.fennel-lang.org/wiki/LanguageServer).

You can also [create your own docsets](docs/docsets.md) for libraries and
frameworks that don't already have one published.

## Origin and license
fennel-language-server is a fork of
[`fennel-ls`](https://git.sr.ht/~xerool/fennel-ls), which is licensed under the
MIT license. This project keeps the same license; see LICENSE for more info.
This repository also contains files from other projects:

* `fennel` and `deps/fennel.lua` are compiled from [fennel](https://git.sr.ht/~technomancy/fennel) [MIT license]
* `deps/dkjson.lua` is from [dkjson](http://dkolf.de/dkjson-lua/) [MIT license]
* `deps/faith.lua` is from [faith](https://git.sr.ht/~technomancy/faith) [MIT license] (test only)
* `deps/pl/stringio.lua` is from [Penlight](https://github.com/lunarmodules/Penlight) [MIT license] (test only)
* `src/fennel-ls/docs/generated/*` contains files generated from other sources. It contains information from:
  * the [lua](https://lua.org) reference [MIT license]
  * [TIC80's "learn" webpage](https://tic80.com/learn) [MIT license]
