(local faith (require :faith))
(local dkjson (require :dkjson))
(local config (require :fennel-ls.config))
(local docs (require :fennel-ls.docs))

(fn read-schema []
  (let [file (assert (io.open "docs/flsproject.schema.json" "r"))
        text (file:read :*a)]
    (file:close)
    (assert (dkjson.decode text))))

(fn test-schema []
  (let [schema (read-schema)
        properties schema.properties]
    (faith.= "http://json-schema.org/draft-07/schema#" schema.$schema)
    (faith.= "https://raw.githubusercontent.com/tokyob0t/fennel-language-server/main/docs/flsproject.schema.json"
             schema.$id)
    (faith.= "object" schema.type)
    (faith.= false schema.additionalProperties)
    (faith.= "string" (. properties "$schema" :type))
    (each [key _ (pairs config.default-configuration)]
      (faith.is (. properties key) (.. "missing schema property " key)))
    (faith.= (docs.known-lua-versions) (. properties "lua-version" :enum))
    (faith.= "boolean" (. properties "libraries" :additionalProperties :type))
    (faith.= "string" (. properties "plugins" :items :type))
    (faith.is (. properties "lints" :properties "unused-definition"))
    (faith.is (. properties "lints" :properties "invalid-flsproject-settings"))
    (faith.is (. properties "lints" :properties "nested-associative-operator"))
    (each [_ lint (pairs (. properties "lints" :properties))]
      (faith.= "boolean" lint.type))
    (faith.= "boolean" (. properties "lints" :additionalProperties :type)))
  nil)

{: test-schema}
