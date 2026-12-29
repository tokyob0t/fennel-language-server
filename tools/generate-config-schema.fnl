(local json (require :dkjson))
(local config (require :fennel-ls.config))
(local docs (require :fennel-ls.docs))

(local schema-url
  "https://raw.githubusercontent.com/tokyob0t/fennel-language-server/main/docs/flsproject.schema.json")

(fn sorted-keys [tbl]
  (doto (icollect [k (pairs tbl)] k)
    table.sort))

(fn object [order tbl]
  (setmetatable tbl {:__jsonorder order}))

(fn empty-object []
  (setmetatable {} {:__jsontype "object"}))

(local option-types
  {:auto-import "boolean"
   :compiler-instruction-limit "number"
   :extra-globals "string"
   :fennel-path "string"
   :fnlfmt "boolean"
   :fnlfmt-command "string"
   :libraries "object"
   :lints "object"
   :lua-version "string"
   :macro-path "string"
   :package-path "string"
   :plugins "array"
   :search-step-limit "number"})

(local descriptions
  {:auto-import "Offer auto-import completions for modules and macros when true."
   :compiler-instruction-limit "Maximum number of VM instructions used to compile a single form; -1 disables the limit."
   :extra-globals "Space-separated list of additional global identifiers that are allowed."
   :fennel-path "Semicolon-separated search path for Fennel modules."
   :fnlfmt "Enable whole-document formatting with fnlfmt when true."
   :fnlfmt-command "Command used to format documents when fnlfmt is enabled."
   :libraries "Docset libraries to load. Keys are docset names; values enable or disable them."
   :lints "Lint settings. Keys are lint names; values enable or disable them."
   :lua-version "Lua version to target."
   :macro-path "Semicolon-separated search path for Fennel macro modules."
   :package-path "Semicolon-separated search path for Lua modules. Defaults to Lua's package.path."
   :plugins "Paths to Fennel plugin files that add custom lints."
   :search-step-limit "Maximum number of analyzer steps for one search; -1 disables the limit."})

(fn lints-schema []
  (let [lint-defaults (. config.default-configuration :lints)
        properties {}]
    (each [_ name (ipairs (sorted-keys lint-defaults))]
      (let [option (. lint-defaults name)]
        (tset properties name
              (object ["type" "default"]
                      {:type "boolean"
                       :default (. option :default-value)}))))
    (let [names (sorted-keys properties)
          ordered {}]
      (each [_ name (ipairs names)]
        (tset ordered name (. properties name)))
      (object ["type" "description" "properties" "additionalProperties"]
              {:type "object"
               :description (. descriptions :lints)
               :properties (object names ordered)
               :additionalProperties {:type "boolean"}}))))

(fn option-schema [key option]
  (let [type (. option-types key)
        base {:type type
              :description (. descriptions key)
              :default (. option :default-value)}]
    (case key
      :lua-version
      (do
        (tset base :enum (docs.known-lua-versions))
        (object ["type" "description" "enum" "default"] base))
      :libraries
      (do
        (tset base :additionalProperties {:type "boolean"})
        (tset base :default (empty-object))
        (object ["type" "description" "additionalProperties" "default"] base))
      :lints
      (lints-schema)
      :package-path
      (object ["type" "description"]
              {:type "string"
               :description (. descriptions key)})
      :plugins
      (do
        (tset base :items {:type "string"})
        (object ["type" "description" "items" "default"] base))
      _
      (object ["type" "description" "default"] base))))

(fn build-schema []
  (let [defaults config.default-configuration
        properties {"$schema" (object ["type" "description"]
                                      {:type "string"
                                       :description (.. "JSON Schema URL for " config.config-file-name ".")})}]
    (each [_ key (ipairs (sorted-keys defaults))]
      (tset properties key (option-schema key (. defaults key))))
    (let [keys (sorted-keys properties)
          ordered-properties {}]
      (each [_ key (ipairs keys)]
        (tset ordered-properties key (. properties key)))
      (object ["$schema" "$id" "title" "description" "type" "additionalProperties" "properties"]
              {"$schema" "http://json-schema.org/draft-07/schema#"
               "$id" schema-url
               "title" "fennel-ls configuration"
               "description" (.. "Configuration for fennel-ls in " config.config-file-name ".")
               "type" "object"
               "additionalProperties" false
               "properties" (object keys ordered-properties)}))))

(print (json.encode (build-schema) {:indent true}))
