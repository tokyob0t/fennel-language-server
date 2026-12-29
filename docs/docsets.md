# fennel-ls external library documentation

fennel-ls can load external documentation and completion information for
situations where it's not available at runtime.

## Installing docsets

The documentation files (also called docsets) are loaded from
`~/.local/share/fennel-ls/docsets/` and they are regular Lua files that contain
a single table describing the information to be displayed by the language
server.

> fennel-ls follows the XDG base directory convention, so if you changed
> `$XDG_DATA_HOME` the files will be loaded from the location you specified.

To install a new docset and make it available to fennel-ls, download the `.lua`
file for your library and place it in `~/.local/share/fennel-ls/docsets/`.

> You can find a list of the available docsets on the [Fennel
> wiki](https://dev.fennel-lang.org/wiki/LanguageServer).

Next, you have to tell fennel-ls to load this library by adding it to the
`.flsproject.json` file at the root of your project.

```json
{"libraries": {"library-name": true}}
```

The library name you specify here must match the name of the docset file you
downloaded.

Restart the LSP client or your editor and the new completions should be
available.

## Project-local docsets

Docsets can also live inside the project, which keeps them out of your home
directory and makes them travel with the repository:

```
my-project/
├── .fennel-ls/
│   └── docsets/
│       ├── nvim.fnl
│       └── tic80.lua
└── .flsproject.json
```

Every `.lua` or `.fnl` file in `<project>/.fennel-ls/docsets/` is **enabled
automatically**; the file's base name is the library name, so `nvim.fnl`
provides the `nvim` library without a `"libraries"` entry.

- Workspace docsets take precedence over global docsets with the same name.
- `.lua` wins over `.fnl` when both exist for the same library.
- Set `{"libraries": {"nvim": false}}` to opt out of an auto-discovered docset.
- Restart the LSP client after adding or changing a docset.

The files are plain Fennel or Lua tables, so a `.fnl` docset does not need to be
compiled before use. See [Creating docsets](#creating-docsets) for the format.

## Creating docsets

The top level Lua table in the docset should contain symbol names as keys and
*bindings* as values. These examples use Fennel syntax, so they should
be compiled to Lua before installation or distribution.

```fennel
{:symbol-a {
    ;; binding table
  }
 :symbol-b {
    ;; binding table
 }}
```

Each binding is table that describes that symbol. This is an example from the
Tic-80 library:

```fennel
{:binding "elli"
 :metadata {:fls/itemKind "Function"
            :fnl/arglist ["x" "y" "a" "b" "color"]
            :fnl/docstring "This function draws a filled ellipse of the desired
a, b radiuses and color with its center at x, y.
"}}
```

- `binding` is the full name of the symbol, so if this symbol is part of a
  module the name should be in the form `module.symbol`; if it doesn't
  have a dot in it then it's interpreted as a global.

- `fls/itemKind` describes the kind of this symbol, it can be any one of the
  [CompletionItemKind](https://microsoft.github.io/language-server-protocol/specifications/lsp/3.17/specification/#completionItemKind)
  values from the LSP specification.

- `fnl/arglist` and `fnl/docstring` should follow the usual Fennel conventions.

- `returns` is optional. See [Return values](#return-values).

### Return values

A binding can declare what a function returns with `:returns`. A single table
describes the first return value; a sequential table describes multiple return
values in order. Each return descriptor uses the same `:metadata` and `:fields`
format as a binding:

```fennel
{:binding "make-image"
 :metadata {:fls/itemKind "Function"
            :fnl/arglist ["filename"]
            :fnl/docstring "Loads an image."}
 :returns {:metadata {:fls/itemKind "Module"
                      :fls/type "Image"
                      :fnl/docstring "An Image object."}
           :fields {:getDimensions {:binding "Image:getDimensions"
                                    :metadata {:fls/itemKind "Method"
                                               :fnl/arglist ["self"]
                                               :fnl/docstring "Returns width and height."}}}}}
```

When a local is assigned from a call, fennel-ls follows the return descriptor:
hover on the local shows the returned metadata, dot/colon completion lists the
returned `:fields`, and the fields themselves can declare their own `:returns`
for chained calls.

- `fls/type` is an optional short type label shown in hover instead of a
  generated field table (for example `"string"`, `"number"`, or `"Image"`).
  Function signatures from `fnl/arglist` still take precedence.

- Multiple return values use a sequential `:returns` table:

```fennel
{:binding "split"
 :metadata {:fls/itemKind "Function"
            :fnl/arglist ["value"]
            :fnl/docstring "Splits a value into two halves."}
 :returns [{:metadata {:fls/type "string"
                        :fnl/docstring "The first half."}}
           {:metadata {:fls/type "string"
                        :fnl/docstring "The second half."}}]}
```

Return information comes only from docset metadata; fennel-ls does not infer
types or fields for arbitrary functions without a docset entry.

Symbols can also have sub-symbols, represented as fields in the binding
table. This is an example from the LÖVE library:

```fennel
{:love {:binding "love"
        :metadata {:fls/itemKind "Module"
                   :fnl/docstring "Modules can have documentation too"}
        :fields {:conf {:binding "love.conf"
                        :metadata {:fls/itemKind "Function"
                                   :fnl/arglist ["t"]
                                   :fnl/docstring "Using the love.conf function,
you can set some configuration options, [...]"}
```

### Complete example

Here is a simplified complete example to show all the pieces together, mainly
the top level table that contains all the bindings.

```fennel
{
 {:math {:binding "math"
         :metadata {:fls/itemKind "Module"
                    :fnl/docstring "A module for math functions"}
         :fields {:atan {:binding "math.atan"
                         :metadata {:fls/itemKind "Function"
                                    :fnl/arglist [a]
                                    :fnl/docstring "Arc tangent"}
                         :returns {:metadata {:fls/type "number"
                                              :fnl/docstring "The arc tangent of a."}}}
                  :phi {:binding "math.phi"
                        :metadata {:fls/itemKind "Constant"
                                   :fnl/docstring "It's golden!"}}}}}

 {:config {:binding "config"
           :metadata {:fls/itemKind "Function"
                      :fnl/arglist []
                      :fnl/docstring "A function to read the config options"}}}
}
```

The easiest way of generating this format is to create the table in a Fennel
script and then serializing it using the `fennel.view` function.

## Compilation

Finally, to be usable by fennel-ls the table needs to be compiled to Lua and
installed in the docsets directory. Consider publishing them over HTTP
and adding them to [the wiki](https://dev.fennel-lang.org/wiki/LanguageServer)
if they are likely to be useful to other Fennel developers.

```sh
fennel --compile library-docset.fnl > library-docset.lua
cp library-docset.lua $HOME/.local/share/fennel-ls/docsets/
```

Refer to the
[fennel-ls-docsets](https://git.sr.ht/~technomancy/fennel-ls-docsets) repository
for an example of how to script these steps.
