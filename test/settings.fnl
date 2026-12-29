(local faith (require :faith))
(local config (require :fennel-ls.config))
(local {: create-client} (require :test.utils))

(fn test-path []
  (let [{: client : uri : cursor :locations [location]}
        (create-client
          {:modname.fnl "{:this-is-in-modname {:this :one :isnt :on :the :path}}"
           :modname/modname/modname/modname.fnl "(fn ==this-is-in-modname== [] nil) {: this-is-in-modname}"
           :main.fnl "(local {: this-is-in-mod|name} (require :modname))"
           :.flsproject.json "{\"fennel-path\": \"./?/?/?/?.fnl\"}"})
        [response] (client:definition uri cursor)]
    (faith.= location response.result
      "error message")))

(fn get-diagnostics [file-contents]
  (let [{: uri : client} (create-client file-contents)]
    (. (client:diagnostic uri) 1 :result :items)))

  ;; TODO fix macros to use a custom searcher
  ; (let [{: diagnostics}
  ;       (create-client
  ;         {:modname.fnl "{:this-is-in-modname {:this :one :isnt :on :the :path}}"
  ;          :modname/modname/modname/modname.fnl "(fn this-is-in-modname [] nil) {: this-is-in-modname}"
  ;          :main.fnl "(import-macros {: this-is-in-modname} :modname)
  ;                     (this-is-in-modname)"}
  ;         {:settings {:fennel-ls {:macro-path "./?/?/?/?.fnl"}}})]
  ;   (faith.= [] diagnostics) "if the import-macros fails it generates a diagnostic (for now at least)")
  ; nil)

  ;; (it "recompiles modules if the macro files are modified)"

  ;; (it "can infer the macro path from fennel-path"
  ;;   (local client (doto [] ({:settings {:fennel-ls {:fennel-path "./?/?/?/?.fnl"}}))))

(fn test-extra-globals []
  (let [good (get-diagnostics {:main.fnl "(foo-100 bar :baz)"
                               :.flsproject.json "{\"extra-globals\": \"foo-100 bar\"}"})
        bad (get-diagnostics {:main.fnl "(foo-100 bar :baz)"
                              :.flsproject.json "{}"})]
    (faith.= [] good)
    (faith.not= [] bad))
  nil)

  ;; (it "can turn off strict globals"
  ;;   (local client (doto [] (setup-server {:fennel-ls {:lints {:globals false}}}))))

  ;; (it "can treat globals as a warning instead of an error"
  ;;   (local client (doto [] (setup-server {:fennel-ls {:diagnostics {:E202 "warning"}}})))))

(fn test-lints []
  (let [good (get-diagnostics {:main.fnl "(local x 10)"
                               :.flsproject.json "{\"lints\": {\"unused-definition\": false}}"
                               })
        bad (get-diagnostics {:main.fnl "(local x 10)"
                              :.flsproject.json "{}"})]
    (faith.= [] good)
    (faith.not= [] bad))
  nil)

(fn test-editing-settings []
  (let [{: client : uri} (create-client {:main.fnl ""
                                         :.flsproject.json "{}"})
        uri (uri:gsub "main%.fnl$" ".flsproject.json")]
    (client:pretend-this-file-exists! uri "{\"extra-globals\": \"my-new-global\"}")
    (client:did-save uri)
    (faith.= "my-new-global" client.server.configuration.extra-globals)
    (local _ nil))
  nil)

(fn test-config-validation []
  (let [{: initialize-response} (create-client {:main.fnl ""
                                                :.flsproject.json "{\"lua-version\": \"lua5.0\"}"})
        [_init show] initialize-response]
    (faith.= "window/showMessage" show.method)
    (faith.match "doesn't know about lua version lua5.0" show.params.message))
  (let [{: initialize-response : client} (create-client {:main.fnl ""
                                                         :.flsproject.json "{\"libraries\": {\"nasilemak\": true}}"})
        [_init show] initialize-response]
    ;; showMessage
    (faith.= "window/showMessage" show.method)
    (faith.match "Could not find docset for library nasilemak"
                 show.params.message)
    ;; diagnostic
    (client:open-file! (.. client.server.root-uri "/.flsproject.json")
                       "{\"libraries\": {\"nasilemak\": true}}")
    (let [[diagnostics] (client:diagnostic (.. client.server.root-uri "/.flsproject.json"))]
      (faith.match "Could not find docset for library nasilemak"
                   (. diagnostics.result.items 1 :message))))
  nil)

(fn test-infinite-macro []
  (when (not debug.debug)
    (faith.skip))
  (let [diagnostics (get-diagnostics {:main.fnl "(macro infinite [] (while true nil))\n(infinite)\n"
                                      :.flsproject.json "{\"compiler-instruction-limit\": 25000}"})]
    (faith.= "instruction limit reached"
             (?. diagnostics 1 :message)))
  (let [diagnostics (get-diagnostics {:main.fnl "(macro finite [] (while false nil))\n(finite)\n"
                                      :.flsproject.json "{\"compiler-instruction-limit\": 25000}"})]
    (faith.= [] diagnostics))
  nil)

(fn test-search-step-limit-setting []
  (faith.= 1000 (. (config.make-configuration {} (fn [_] nil)) :search-step-limit))
  (faith.= 5 (. (config.make-configuration {:search-step-limit 5} (fn [_] nil)) :search-step-limit))
  nil)

(fn test-package-path-setting []
  (let [defaults (config.make-configuration {} (fn [_] nil))]
    (faith.= package.path defaults.package-path))
  (let [configured (config.make-configuration {:package-path "./?.lua;./?/init.lua"}
                                                (fn [_] nil))]
    (faith.= "./?.lua;./?/init.lua" configured.package-path))
  nil)

(fn test-json-config []
  ;; $schema is accepted and ignored
  (let [schema "https://raw.githubusercontent.com/tokyob0t/fennel-language-server/main/docs/flsproject.schema.json"
        {: client : initialize-response}
        (create-client {:main.fnl ""
                        :.flsproject.json (.. "{\"$schema\": \"" schema "\","
                                              "\"extra-globals\": \"schema-global\"}")})]
    (faith.= "schema-global" client.server.configuration.extra-globals)
    (faith.= 1 (length initialize-response)))
  ;; only the dotfile is discovered
  (let [{: client} (create-client {:main.fnl ""
                                   :flsproject.json "{\"extra-globals\": \"ignored-global\"}"})]
    (faith.= "" client.server.configuration.extra-globals))
  ;; invalid settings produce a diagnostic on the JSON value
  (let [{: client} (create-client {:main.fnl ""
                                   :.flsproject.json "{\n  \"unknown-setting\": true\n}"})
        uri (.. client.server.root-uri "/.flsproject.json")
        [diagnostics] (client:diagnostic uri)
        diagnostic (. diagnostics.result.items 1)]
    (faith.= "invalid-flsproject-settings" diagnostic.code)
    (faith.= 1 diagnostic.range.start.line)
    (faith.is (< diagnostic.range.start.character diagnostic.range.end.character)))
  ;; malformed JSON is reported both on startup and in the file
  (let [{: client : initialize-response}
        (create-client {:main.fnl ""
                        :.flsproject.json "{\"lua-version\": }"})
        [_init show] initialize-response]
    (faith.= "window/showMessage" show.method)
    (faith.match "line 1" show.params.message)
    (client:open-file! (.. client.server.root-uri "/.flsproject.json")
                       "{\"lua-version\": }")
    (let [[diagnostics] (client:diagnostic (.. client.server.root-uri "/.flsproject.json"))]
      (faith.= "invalid-flsproject-settings" (. diagnostics.result.items 1 :code))))
  ;; root must be an object
  (let [{: initialize-response}
        (create-client {:main.fnl ""
                        :.flsproject.json "[]"})
        [_init show] initialize-response]
    (faith.= "window/showMessage" show.method)
    (faith.match "must contain a JSON object" show.params.message))
  nil)

(fn test-explicit-config-path []
  (let [{: client} (create-client {:main.fnl ""})
        custom-uri (.. client.server.root-uri "/custom.json")]
    (set client.server.config-path "custom.json")
    (client:pretend-this-file-exists! custom-uri "{\"extra-globals\": \"custom-global\"}")
    (config.reload client.server)
    (faith.= custom-uri (config.flsproject-path client.server))
    (faith.= "custom-global" client.server.configuration.extra-globals))
  nil)

(fn test-legacy-config-warning []
  (let [{: client : initialize-response}
        (create-client {:main.fnl ""
                        :.flsproject.fnl "{:extra-globals \"legacy-global\"}"})
        [_init show] initialize-response]
    (faith.= "" client.server.configuration.extra-globals)
    (faith.= "window/showMessage" show.method)
    (faith.match "no longer reads" show.params.message)
    (faith.match "migrate it to .flsproject.json" show.params.message))
  ;; having the JSON config suppresses the legacy warning
  (let [{: client : initialize-response}
        (create-client {:main.fnl ""
                        :.flsproject.json "{\"extra-globals\": \"json-global\"}"
                        :.flsproject.fnl "{:extra-globals \"legacy-global\"}"})]
    (faith.= "json-global" client.server.configuration.extra-globals)
    (faith.= 1 (length initialize-response)))
  nil)

{: test-path
 : test-extra-globals
 : test-lints
 : test-config-validation
 : test-editing-settings
 : test-infinite-macro
 : test-search-step-limit-setting
 : test-package-path-setting
 : test-json-config
 : test-explicit-config-path
 : test-legacy-config-warning}
