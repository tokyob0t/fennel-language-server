## NAME

fennel-ls - Intelligent editing features for fennel files.

## SYNOPSIS

**fennel-ls** [**-\-lint** _filename_] | [**-\-fix** _filename_] | [**-\-help**]

## DESCRIPTION

This document has information on how to configure and use fennel-ls after you
[installed it](installation.md).

## OPTIONS

**-\-lint** _filename [...filename]_
Prints diagnostics for the files given. A successful exit code
indicates no problems were found.

**fennel-ls** **-\-fix** [-y] [_filename_] [...]

Run suggested fixes from linters on files.

**-\-config** _filename_
Use the given JSON configuration file instead of `.flsproject.json`.

**-\-help** Display usage summary.

With no arguments, it waits for Language Server Protocol messages on stdin.

fennel-ls can be used with no configuration beyond connecting it to your text
editor, but if you are using external libraries you will need to add them to
the configuration to get completions, documentation, and correct diagnostics.

If a [docset is available](https://dev.fennel-lang.org/wiki/LanguageServer) for the
library you are using:

- download it and place it in `~/.local/share/fennel-ls/docsets/`
- create a `.flsproject.json` in the root directory of your project
- add the docset to it, it must match the name of the file you downloaded,
  without the `.lua` extension:
  ```json
  {
    "libraries": {
      "library-name": true
    }
  }
  ```

If a docset is not available, add the globals created by the library to the
`extra-globals` field, separated by spaces, so that they are not reported as
errors:

```json
{
  "extra-globals": "module1 module2 function1 function2"
}
```

The rest of this document provides additional details on the configuration and
usage of fennel-ls.

## CONFIGURATION

fennel-ls is configured with a JSON file named `.flsproject.json` in the root
of your project. JSON does not support comments or trailing commas. An empty
object `{}` is a valid configuration and serves as a marker to indicate where
the project root is located.

The configuration file can use the [JSON Schema](flsproject.schema.json) to get
validation and completion in editors that support JSON Schema. Reference the
published schema with `$schema`; fennel-ls accepts the key and ignores it when
loading settings:

```json
{
  "$schema": "https://raw.githubusercontent.com/tokyob0t/fennel-language-server/main/docs/flsproject.schema.json"
}
```

A local example is available at
[`docs/examples/flsproject.json`](examples/flsproject.json).

Older Fennel configuration files (`.flsproject.fnl` and `flsproject.fnl`) are
no longer loaded. If fennel-ls starts without `.flsproject.json` and finds one
of those legacy files, it sends a warning message asking you to migrate. The
old non-dot `flsproject.json` name is also not loaded. To migrate, convert the
Fennel table to a JSON object and rename the file to `.flsproject.json`, for
example:

```fennel
;; .flsproject.fnl
{:lua-version "lua5.4"
 :lints {:unused-definition false}
 :extra-globals "love"}
```

becomes:

```json
{
  "lua-version": "lua5.4",
  "lints": {
    "unused-definition": false
  },
  "extra-globals": "love"
}
```

`--config PATH` also expects a JSON configuration file.

The default settings are below, you only need to provide the settings you want
to change. The `lints` table shows a few examples; all lint names and their
defaults are available from the schema and in the [lint reference](lints.md).

```json
{
  "fennel-path": "./?.fnl;./?/init.fnl;src/?.fnl;src/?/init.fnl",
  "macro-path": "./?.fnlm;./?/init.fnlm;./?.fnl;./?/init-macros.fnl;./?/init.fnl;src/?.fnlm;src/?/init.fnlm;src/?.fnl;src/?/init-macros.fnl;src/?/init.fnl",
  "package-path": "./?.lua;./?/init.lua",
  "lua-version": "lua54",
  "libraries": {},
  "plugins": [],
  "extra-globals": "",
  "fnlfmt": false,
  "fnlfmt-command": "fnlfmt",
  "auto-import": true,
  "compiler-instruction-limit": -1,
  "search-step-limit": 1000,
  "lints": {
    "unused-definition": true,
    "no-decreasing-comparison": false
  }
}
```

- `fennel-path`: Semicolon-separated search path for Fennel modules.
- `macro-path`: Semicolon-separated search path for Fennel macro modules.
- `package-path`: Semicolon-separated search path for Lua modules. It follows
  Lua's `package.path` conventions (`?` is replaced by the module name with
  dots changed to directory separators, and `?/init.lua` supports packages
  with an `init.lua`). By default fennel-ls uses the `package.path` of the Lua
  interpreter running the server; the example above shows only the usual
  relative patterns. `require` resolves both Fennel modules from `fennel-path`
  and Lua modules from `package-path`, completing them hierarchically and
  showing a file preview in completion documentation.
- `extra-globals`: Space-separated list of allowed global identifiers that will
  be added to a set of predefined Lua globals.

  These identifiers and any of their fields will be considered valid and won't
  produce diagnostics. Use this when importing a library for which
  documentation is not available.

- `lua-version`: The Lua version to target. One of `lua5.1`, `lua5.2`,
  `lua5.3`, `lua5.4`, `lua5.5`, `lua51`, `lua52`, `lua53`, `lua54`, `lua55`,
  `intersection`, or `union`.

  `intersection` represents the APIs that are available in *every* supported
  Lua version, `union` represents APIs available in *any* version.

- `libraries`: This setting controls which extra documentation fennel-ls will
  load in your environment. Each entry in the object is the name of the library
  and a boolean, `true` to enable the library.

  The name of the library is the name of a file that will be loaded from
  `~/.local/share/fennel-ls/docsets/` after appending the `.lua` (or `.fnl`)
  extension.

  For example, if the object contains `{"love2d": true}` the file `love2d.lua`
  will be loaded from `~/.local/share/fennel-ls/docsets/`.

  Docsets placed in `<project>/.fennel-ls/docsets/` are discovered
  automatically and do not need an entry here. The file may use the `.lua` or
  `.fnl` extension, the base name is the library name, and a workspace docset
  takes precedence over a global one with the same name. Use
  `{"libraries": {"name": false}}` to disable an auto-discovered docset.

  The available docsets are listed on the [Fennel
  wiki](https://dev.fennel-lang.org/wiki/LanguageServer).

  See the full [docsets documentation](docsets.md) for more information on how
  to find, install, or create docsets.

  > fennel-ls respects the XDG convention, so if you changed `$XDG_DATA_HOME`
  > the files will be loaded from the location you specified.

- `plugins`: List of files which will be loaded as plugins. See the
  [linting documentation](linting.md) for details about how to write plugins.

- `fnlfmt`: Opt-in whole-document formatting. When `true`, fennel-ls pipes the
  buffer through `fnlfmt-command` (default `"fnlfmt"`) and replaces the document
  with its output. The server does nothing when the command is missing or exits
  non-zero, and the formatting capability is only advertised when this is
  enabled.

- `auto-import`: When `true` (the default), completing an identifier that
  matches a module name also offers a completion that inserts
  `(local name (require :module))` at the top of the file. In call position,
  completing a macro exported by a `.fnlm` or `init-macros.fnl` module on
  `macro-path` inserts `(import-macros {: macro} :module)` instead. If the
  file already imports macros from that module with a map destructure, the
  macro is merged into that existing map. Set it to `false` to disable these
  items.

- `compiler-instruction-limit`: Maximum number of VM instructions used to
  compile a single form. `-1` (the default) disables the limit. Use a positive
  number to stop macros that loop forever from freezing the editor.

- `search-step-limit`: Maximum number of analyzer steps for one search. `-1`
  disables the limit; the default is `1000`, which keeps cyclic field
  definitions from looping forever.

- `lints`: Object mapping lint names to booleans. Use `false` to disable a lint
  or `true` to enable it. Plugin lints can also be configured here.

## USAGE

Fennel-ls *cannot* tell the difference between a regular file and a macro file.
You can ask fennel-ls to **treat your file as a macro file** if the first line
exactly matches `;; fennel-ls: macro-file`. Expect this to change at some point
in the future when I come up with a better way to specify which files are meant
to be macro files.

## FEATURES

| Feature         | Locals | Fields | Builtin Globals | Across Files | Builtins | Macros | User globals |
| --------------- | ------ | ------ | --------------- | ------------ | -------- | ------ | ------------ |
| Completions     | [X]    | [X]    | [X]             | [X]          | [X]      | [X]    | [ ]          |
| Hover           | [X]    | [X]    | [X]             | [X]          | [X]      | [X]    | [ ]          |
| Goto Definition | [X]    | [X]    | N/A             | [X]          | N/A      | [ ]    | [ ]          |
| Rename          | [X]    | [ ]    | N/A             | [ ]          | N/A      | [ ]    | [ ]          |
| Goto Reference  | [X]    | [ ]    | [ ]             | [ ]          | [ ]      | [ ]    | [ ]          |

Table fields are completed only when accessing the table with `.` or `:`. A
plain identifier completes visible bindings, globals, macros, and specials
without expanding their nested fields.

Fennel-ls can report all fennel compiler errors, plus a few custom lints.

Unused locals will be flagged unless they begin or end with an underscore. If
you have a local that is unused in your code but necessary for pattern matching
purposes, it's recommended to put an underscore at the end. For example:

```fennel
(case [1 1 2 3 5 8]
  [a_ a_] (print "First two elements are equal"))
```

## LICENSE

Copyright © 2023-2025, Released under the MIT/X11 license
