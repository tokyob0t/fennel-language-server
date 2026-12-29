-- a fake external docset
return {translate = { binding = "translate",
                      metadata = {
                          ["fls/itemKind"] = "Function",
                          ["fnl/arglist"] = {"str", "from", "to"},
                          ["fnl/docstring"] = "convert from one lanugage to another"
                      }},
        ["make-thing"] = { binding = "make-thing",
                       metadata = {
                           ["fls/itemKind"] = "Function",
                           ["fnl/arglist"] = {},
                           ["fnl/docstring"] = "Creates a thing."
                       },
                       returns = {
                           metadata = {
                               ["fls/itemKind"] = "Module",
                               ["fnl/docstring"] = "A thing with methods."
                           },
                           fields = {
                               poke = { binding = "thing:poke",
                                        metadata = {
                                            ["fls/itemKind"] = "Method",
                                            ["fnl/arglist"] = {"self"},
                                            ["fnl/docstring"] = "Pokes the thing."
                                        },
                                        returns = {
                                            metadata = {
                                                ["fls/type"] = "string",
                                                ["fnl/docstring"] = "The poke result."
                                            }
                                        }},
                               label = { binding = "thing.label",
                                         metadata = {
                                             ["fls/itemKind"] = "Field",
                                             ["fnl/docstring"] = "The label."
                                         }}
                           }
                       }},
        split = { binding = "split",
                  metadata = {
                      ["fls/itemKind"] = "Function",
                      ["fnl/arglist"] = {"value"},
                      ["fnl/docstring"] = "Splits a value into two halves."
                  },
                  returns = {
                      { metadata = { ["fls/type"] = "string",
                                     ["fnl/docstring"] = "The first half." } },
                      { metadata = { ["fls/type"] = "string",
                                     ["fnl/docstring"] = "The second half." } }
                  }}}
