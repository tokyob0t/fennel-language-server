(local faith (require :faith))
(local {: create-client
        : position-past-end-of-text} (require :test.utils))
(local {: view} (require :fennel))

(local kinds
  {:Text 1 :Method 2 :Function 3 :Constructor 4 :Field 5 :Variable 6 :Class 7
   :Interface 8 :Module 9 :Property 10 :Unit 11 :Value 12 :Enum 13 :Keyword 14
   :Snippet 15 :Color 16 :File 17 :Reference 18 :Folder 19 :EnumMember 20
   :Constant 21 :Struct 22 :Event 23 :Operator 24 :TypeParameter 25})

(fn find [client params e]
  (let [completions (or params.items params)]
    (accumulate [result nil
                 i c (ipairs completions)
                 &until result]
      (let [c (if params.itemDefaults
                (let [merged (collect [k v (pairs c)] k v)]
                  (each [k v (pairs params.itemDefaults)]
                    (when (= nil (. merged k))
                      (tset merged k v)))
                  merged)
                c)]
        (if (or (and (= (type e) :string)
                     (= c.label e))
                (and (= (type e) :table)
                     (or (= e.label nil)
                         (and (= (type e.label) :string) (= e.label c.label))
                         (and (= (type e.label) :function) (e.label c.label)))
                     (or (= e.kind nil)
                         (and (= (type e.kind) :number) (= e.kind c.kind))
                         (and (= (type e.kind) :function) (e.kind c.kind)))
                     (or (= e.filterText nil)
                         (and (= (type e.filterText) :string) (= e.filterText c.filterText))
                         (and (= (type e.filterText) :function) (e.filterText c.filterText)))
                     (or (= e.insertText nil)
                         (and (= (type e.insertText) :string) (= e.insertText c.insertText))
                         (and (= (type e.insertText) :function) (e.insertText c.insertText)))
                     (or (= e.insertTextFormat nil)
                         (and (= (type e.insertTextFormat) :number) (= e.insertTextFormat c.insertTextFormat))
                         (and (= (type e.insertTextFormat) :function) (e.insertTextFormat c.insertTextFormat)))
                     (or (= e.documentation nil)
                         (let [c (if params.items (-> (client:completion-item-resolve c)
                                                      (. 1 :result))
                                                  c)]
                          (or
                            (and (= (type e.documentation) :string) (= e.documentation c.documentation))
                            (and (= (type e.documentation) :function) (e.documentation c.documentation))
                            (and (= e.documentation true) (not= nil c.documentation)))))
                     (or (= e.textEdit nil)
                         (let [c-textEdit (or c.textEdit {:range c.editRange :newText (or c.insertText c.label)})]
                           (and (= (type e.textEdit) :table)
                                (= e.textEdit.range.start.line      c-textEdit.range.start.line)
                                (= e.textEdit.range.start.character c-textEdit.range.start.character)
                                (= e.textEdit.range.end.line        c-textEdit.range.end.line)
                                (= e.textEdit.range.end.character   c-textEdit.range.end.character)
                                (= e.textEdit.newText c-textEdit.newText)))
                         (and (= (type e.textEdit) :function) (e.textEdit c.textEdit)))))
          i)))))

(fn check [file-contents expected unexpected ?bad-completions? ?config ?snippets?]
  (let [{: client : uri : cursor : text} (create-client file-contents (if (not ?bad-completions?)
                                                                          {:capabilities
                                                                           {:textDocument
                                                                            {:completion
                                                                             {:completionList
                                                                              {:itemDefaults
                                                                               [:editRange :data]}
                                                                              :completionItem
                                                                              {:snippetSupport ?snippets?}}}}})
                                                                        ?config)
        [{:result ?result}] (client:completion uri
                              (or cursor
                                  (position-past-end-of-text text)))
        completions (or ?result [])]

    (each [_ e (ipairs unexpected)]
      (let [i (find client completions e)]
        (faith.= nil i (.. "Got unexpected completion: " (view e) "\n"
                           "from:    " (view file-contents) "\n"
                           (view (. (or completions.items completions) i) {:escape-newlines? true})))))

    (if (= (type expected) :table)
      (each [_ e (ipairs expected)]
        (let [i (find client completions e)]
          (faith.is i (.. "Didn't get completion: " (view e) "\n"
                          "from:    " (view file-contents) "\n"
                          (if (= (type e) :table)
                            (let [candidate (find client completions {:label e.label})]
                              (if candidate
                                (.. "Candidate that didn't match:\n"
                                    (view (. (or completions.items completions) candidate)
                                          {:escape-newlines? true}))
                                ""))
                            "")))))
      (expected completions))))

(fn test-basic []
  ;; basic scoping rules
  (check "(local yes1 10)
          (fn yes2 [no2])
          (do (local no1 11))
          (let [yes3 (fn [no3] no3)]
            (let [{:item y} {:item {:es4 12}}]
              (fn [yes5 {: yes6}]
                (each [no4 {: no5} (pairs _G)]
                  nil)
                (each [yes7 {: yes8} (pairs _G)]
                  |"
         [:yes1 :yes2 :yes3 :y :yes5 :yes6 :yes7 :yes8
          :_G :debug :table :io :getmetatable :_VERSION :ipairs :pairs :next {:label :setmetatable :kind kinds.Function}
          :true :false :.nan :.inf :nil]
         [:no1 :no2 :no3 :no4 :no5 :+ :y.es4 :table.insert :coroutine.yield
          :this-variable-does-not-exist
          :_G.coroutine.yield
          :_G._G.coroutine.yield
          #(and (= nil $.documentation)
                (not= $.label :yes8))])
  ;; no duplicates
  (check "(let [x 10] (let [x 10] x"
         (fn [completions]
           (faith.= 1 (accumulate [number-of-x 0 _ completion (ipairs completions.items)]
                        (if (= completion.label :x)
                          (+ number-of-x 1)
                          number-of-x))))
         [])
  (check "(let [f| 10] foo foo foo"
         (fn [completions]
           (faith.= 1 (accumulate [number-of-foo 0 _ completion (ipairs completions.items)]
                        (if (= completion.label :foo)
                          (+ number-of-foo 1)
                          number-of-foo))))
         [])
  ;; table fields are only offered on field access
  (check "(local x {:y {:z {:a {:b 1}}}}) ; deep tables
          (local m {}) ; split modules
          (fn m.function [])
          (fn m.method [self])
          (local m2 {:function m.function :method m.method})
          |"
         [:x :m :m2]
         [:x.y :x.y.z.a.b
          :m.function
          :m:method
          :m2.function
          :m2:method])

  ;; regression test for not crashing
  (check "(local x {:field (fn [self])})\n(x::f" [:x:field] [])
  nil)

(fn test-builtin []
  ;; specials and macros are only suggested in callable positions
  (check "(macro funny [] `nil)
          (|)"
         [:do :let :fn :doto :-> :-?>> :?. :funny]
         [])
  (check "(do |)"
         []
         [:do :let :fn :doto :-> :-?>> :?.])
  ;; tricky case
  (check "(doto f |)"
         [:do :let :fn :doto :-> :-?>> :?.]
         [])
  (check "(case [1 2] (|))" [:where] [])
  (check "(case [1 2] (whe|))" [:where] [])
  (check "(match [1 2] (|))" [:where] [])
  (check "(case-try (values 1) (|))" [:where] [])
  (check "(catch (|))" [:where] [])
  (check "(where|)" [] [:where])
  (check "(case [1 2] (where |))" [] [:where])
  nil)


(fn test-local-in-macro []
  (check "(local item 10)\n(case 1 1 it|)" [:item] [])
  nil)

(fn test-field []
  (check
    "(let [my-table {:foo 10 :bar 20}]\n  my-table.|)))"
    [{:label :my-table.foo :kind kinds.Field}
     {:label :my-table.bar :kind kinds.Field}]
    [])
  ;; fields assigned with set/tset are part of the table too
  (check
    "(local my-table {})\n(set my-table.foo 10)\nmy-table.|"
    [{:label :my-table.foo :kind kinds.Field}]
    [])
  (check
    "(local my-table {})\n(tset my-table :bar 20)\nmy-table.|"
    [{:label :my-table.bar :kind kinds.Field}]
    [])
  nil)

(fn test-field-access []
  ;; dot access returns only the fields of the accessed table
  (check {:main.fnl "(local cli (require :cli))\n(cli.|)"
          :cli.fnl "(fn main [] 1)
                    (fn handle-one-message [] 2)
                    {: main : handle-one-message}"}
    ["cli.main" "cli.handle-one-message"]
    ["type" "next" "load" "math" "cli" "string.format"])
  ;; a partially typed field only offers matching fields
  (check {:main.fnl "(local cli (require :cli))\n(cli.ma|)"
          :cli.fnl "(fn main [] 1)
                    (fn handle-one-message [] 2)
                    {: main : handle-one-message}"}
    ["cli.main"]
    ["cli.handle-one-message" "type" "next"])
  ;; nested field paths resolve the base table and only show immediate fields
  (check "(local t {:inner {:a {:b 1}}})\n(t.inner.|)"
    ["t.inner.a"]
    ["t.inner.a.b" "t" "type" "next"])
  ;; colon access lists methods only
  (check "(local x {:field (fn [self]) :plain 1})\n(x:|)"
    ["x:field"]
    ["x.field" "x.plain" "type" "next"])
  (check "(local x {:field (fn [self]) :plain 1})\n(x.|)"
    ["x.field" "x.plain"]
    ["x:field" "type" "next"])
  ;; string methods are completed with a colon
  (check "(let [str :hi]\n  (str:|)"
    ["str:upper" "str:lower"]
    ["str.upper" "str" "type"])
  nil)

(fn test-bare-symbol-completion []
  ;; a plain identifier does not expand into its table fields
  (check {:main.fnl "(local cli (require :cli))\n(cl|)"
          :cli.fnl "(fn main [] 1)
                    (fn handle-one-message [] 2)
                    {: main : handle-one-message}"}
    ["cli"]
    ["cli.main" "cli.handle-one-message"])
  ;; large tables stay quiet until a field is actually accessed
  (let [fields (table.concat
                 (fcollect [i 1 200] (.. ":field" i " " i))
                 " ")]
    (check (.. "(local big {" fields "})\n(big|)")
      ["big"]
      ["big.field1" "big.field200"]))
  nil)

(fn test-docset-returns []
  (let [opts {:libraries {:external true}}]
    (check "(local t (make-thing))\n(t:|)"
           ["t:poke"]
           ["t.label" "t"]
           nil
           opts)
    (check "(local t (make-thing))\n(t.|)"
           ["t.label" "t.poke"]
           ["t" "type" "next"]
           nil
           opts))
  nil)

(fn test-docs []
  ;; things that aren't present in lua5.4 but are in other versions, I guess??
  (local things-that-are-allowed-to-have-missing-docs
    {:lua 1 :set-forcibly! 1}) ;:unpack 1 :setfenv 1 :getfenv 1 :module 1 :newproxy 1 :gcinfo 1 :loadstring 1 :bit 1 :jit 1 :bit32 1})

  (check "(let [x (fn x [a b c]
                    \"docstring\"
                    nil)
                t {: x}]
            (t."
    [:t.x]
    [{:documentation #(= nil $)}
     {:kind #(= nil $)}
     {:label #(= nil $)}])

  (check "(case {}
            identifier |"
         [:identifier]
         []) ; TODO [{:documentation #(= nil $)}])

  (each [_ mode (ipairs [true false])]
    (check "(fn x [a b c]
            \"docstring\"
            nil)
          (let [str :hi]
            (|))"
      [;; builtin specials
       {:label :local
        :kind kinds.Operator
        :documentation true}
       ;; builtin macros
       {:label :-?>
        :kind kinds.Keyword
        :documentation true}
       ;; builtin globals
       {:label :table
        :kind kinds.Module
        :documentation true}
       {:label :_G
        :kind kinds.Variable
        :documentation true}
       ;; things in scope
       {:label :x :kind kinds.Function :documentation true}]
      [{:documentation #(= nil $) :label #(not (. things-that-are-allowed-to-have-missing-docs $))}
       {:kind #(= nil $)          :label #(not (. things-that-are-allowed-to-have-missing-docs $))}
       {:label #(= nil $)}]
      mode))
  nil)

(fn test-module []
  (check
    {:main.fnl "(let [foo (require :fooo)
                      bar (require :baar)]
                    |)"
     :fooo.fnl "(fn my-export [x] (print x))
                {: my-export :constant 10}"
     :baar.fnl "(local M {:constant 10})
                (fn M.my-export [x] (print x))
                M"}
    [:foo :bar]
    [:foo.my-export :foo.constant
     :bar.my-export :bar.constant])
  (check
    {:main.fnl "(let [foo (require :fooo)]
                  foo.|)"
     :fooo.fnl "(fn my-export [x] (print x))
                {: my-export :constant 10}"}
    [:foo.my-export :foo.constant]
    [:foo :bar :type])
  nil)

(fn test-destructure []
  ;; this is in a destructure location, so we don't want all the normal completions
  (check "(local |)
          (print foo)"
    [:foo]
    [:math])
  (check "(let [f|]
            (print foo))"
    [:foo]
    [:math])
  nil)

(fn test-destructure-keys []
  ;; complete the fields exported by the module being destructured
  (check {:my-module.fnl "(fn main [] 1)
                          (fn handle-one-message [] 2)
                          {: main : handle-one-message}"
          :main.fnl "(local {: |} (require :my-module))"}
    [{:label "main" :kind kinds.Field :insertText ":main main"
      :textEdit {:newText ":main main"
                 :range {:start {:line 0 :character 8}
                         :end   {:line 0 :character 10}}}}
     {:label "handle-one-message" :kind kinds.Field}]
    [:math])
  ;; works when part of the key is already typed
  (check {:my-module.fnl "(fn main [] 1) {: main}"
          :main.fnl "(local {:ma|} (require :my-module))"}
    [{:label "main" :insertText ":main main"
      :textEdit {:newText ":main main"
                 :range {:start {:line 0 :character 8}
                         :end   {:line 0 :character 11}}}}]
    [])
  ;; works with no space after the colon
  (check {:my-module.fnl "(fn main [] 1) {: main}"
          :main.fnl "(local {:|} (require :my-module))"}
    [{:label "main" :insertText ":main main"}]
    [])
  ;; works in let bindings
  (check {:my-module.fnl "(fn main [] 1) {: main}"
          :main.fnl "(let [{:|} (require :my-module)] nil)"}
    [{:label "main" :insertText ":main main"}]
    [])
  ;; `import-macros` names a macro module, which lives on the macro path
  (check {:macros.fnlm ";; fennel-ls: macro-file
                        (fn my-macro [] nil)
                        {: my-macro}"
          :main.fnl "(import-macros {: |} :macros)"}
    [{:label "my-macro" :kind kinds.Field :insertText ":my-macro my-macro"
      :textEdit {:newText ":my-macro my-macro"
                 :range {:start {:line 0 :character 16}
                         :end   {:line 0 :character 18}}}}]
    []
    nil
    {:macro-path "?.fnlm"})
  ;; a partially typed macro key is replaced along with its colon
  (check {:macros.fnlm ";; fennel-ls: macro-file
                        (fn my-macro [] nil)
                        {: my-macro}"
          :main.fnl "(import-macros {:my-|} :macros)"}
    [{:label "my-macro" :insertText ":my-macro my-macro"
      :textEdit {:newText ":my-macro my-macro"
                 :range {:start {:line 0 :character 16}
                         :end   {:line 0 :character 20}}}}]
    []
    nil
    {:macro-path "?.fnlm"})
  ;; the macro binding itself is not a key
  (check {:macros.fnlm ";; fennel-ls: macro-file
                        (fn my-macro [] nil)
                        {: my-macro}"
          :main.fnl "(import-macros {: my-macro|} :macros)"}
    []
    [{:label "my-macro" :insertText ":my-macro my-macro"}]
    nil
    {:macro-path "?.fnlm"})
  ;; the binding position is not the key position, so keys aren't offered
  (check {:my-module.fnl "(fn main [] 1) {: main}"
          :main.fnl "(local {: main|} (require :my-module))"}
    []
    [{:label "main" :insertText ":main main"}])
  ;; vector patterns bind positionally, so they have no keys to complete
  (check {:my-module.fnl "(fn main [] 1) {: main}"
          :main.fnl "(local [m|] (require :my-module))"}
    []
    [{:label "main" :insertText ":main main"}])
  ;; fn arguments are not `local`/`let` bindings, so no keys from the next arg
  (check {:my-module.fnl "(fn main [] 1) {: main}"
          :main.fnl "(fn f [{: |} other] other)"}
    []
    [{:label "main" :insertText ":main main"}])
  nil)

(fn macro-config []
  ;; the native macro loader reads from disk, so this one can't be preloaded
  {:macro-path (.. (or (os.getenv :PWD) ".") "/test/fixtures/?.fnlm")})

(fn test-macro-module-fields []
  ;; (import-macros m :mod) binds the module, so its macros complete as fields
  (check {:main.fnl "(import-macros m :macro-module)
                      (m.|)"}
    [{:label "m.my-macro" :kind kinds.Keyword
      :documentation #(and $ (= :string (type $.value))
                           ($.value:find "A documented macro" 1 true))}
     {:label "m.other-macro" :kind kinds.Keyword :documentation true}]
    []
    nil
    (macro-config))
  ;; the module binding itself is still offered, without its macro keys
  (check {:main.fnl "(import-macros m :macro-module)
                      (m|)"}
    [{:label "m" :kind kinds.Keyword}]
    ["m.my-macro" "m.other-macro"]
    nil
    (macro-config))
  ;; destructured imports bind the macros directly, not the module
  (check {:main.fnl "(import-macros {: my-macro} :macro-module)
                      (my-macro|)"}
    [{:label "my-macro" :kind kinds.Keyword
      :documentation #(and $ (= :string (type $.value))
                           ($.value:find "A documented macro" 1 true))}]
    ["m.my-macro"]
    nil
    (macro-config))
  ;; the key completion in `(import-macros {: |} :mod)` resolves its own docs
  ;; even though the import isn't bound yet
  (check {:main.fnl "(import-macros {: |} :macro-module)"}
    [{:label "my-macro" :insertText ":my-macro my-macro"
      :documentation #(and $ (= :string (type $.value))
                           ($.value:find "A documented macro" 1 true))}]
    []
    nil
    (macro-config))
  nil)

(fn test-no-completion []
  ;; comment
  (check "; ("
    []
    [:math])
  ;; inside of a string
  (check "\" (|\n\""
    []
    [:math])
  ;; inside of a string, but the starting quote is on a different line
  (check "\"\n(|\""
    []
    [:math])

  (check "(fn foo| [])"
    []
    ["foo|"])
  nil)

(fn test-compiler-env []
  (check ";; fennel-ls: macro-file\n("
      [:sym :sym? :list :quote :icollect :math :ipairs]
      [:os])
  ;; TODO #73
  ; (check "(macro foo [] (|"
  ;     [:sym :sym? :list :quote :icollect :math]
  ;     [:os])
  nil)

;; ensure that we get completions for both the symbol and the table fields
(fn test-sym-ending-in-delimiter []
  (check "(local a {:b 1 :c 2})
          (local a. 3)
          (set a.|"
    ["a.b" "a.c"]
    ["a."])
  nil)

;; ;; Future tests / features
;; ;; Scope Ordering Rules
;; (it "does not suggest locals past the suggestion location when a symbol is partially typed")
;; (it "does not suggest locals past the suggestion location without a symbol")
;; (it "does not suggest locals past the suggestion point at the top level")
;; (it "does not suggest items from later definitions in the same `let`")
;; (it "does suggest items from earlier definitions in the same `let`")
;; (it "does not suggest macros defined from later definitions")

  ;; (it "offers rich information about module completions")
  ;; (it "offers rich information about macro-module completions")))
;; (it "suggests known module names in `require` and `include` and `import-macros` and `require-macros` and friends")
;; (it "suggests known fn keys when using the `:` special")
;; (it "suggests known keys when using the `.` special")
;; (it "does not suggest special forms for the \"call\" position when a list isn't actually a call, ie destructuring assignment")
;; (it "only suggests tables for `ipairs` / begin work on type checking system")

(fn test-string-field []
  (check "(local t {:foo 1 :bar 2})
          (. t :|)"
    [{:label "foo" :kind kinds.Field :insertText ":foo"
      :textEdit #(and (= ":foo" $.newText)
                      (= 15 $.range.start.character)
                      (= 16 $.range.end.character)
                      (= 1 $.range.start.line))}
     {:label "bar" :insertText ":bar"}]
    [])
  (check "(local t {:foo 1})
          (. t \"|\")"
    [{:label "foo" :insertText "\"foo"}]
    [])
  (check "(local t {:foo 1})
          (: t :|)"
    [{:label "foo" :insertText ":foo"}]
    [])
  (check "(: \"foo\" :|)"
    [{:label "upper"} {:label "lower"} {:label "sub"}]
    [])
  (check "(local t {:foo 1})
          (. t :f|)"
    [{:label "foo" :insertText ":foo"
      :textEdit #(and (= ":foo" $.newText)
                      (= 15 $.range.start.character)
                      (= 17 $.range.end.character))}]
    [])
  nil)

(fn test-snippets []
  (check "(|)"
    [{:label :fn
      :insertText "fn ${1:name} [${2:args}] ${3:body}"
      :insertTextFormat 2}
     {:label :λ
      :insertText "λ [${1:args}] ${2:body}"
      :insertTextFormat 2}
     {:label :lambda
      :insertText "lambda [${1:args}] ${2:body}"
      :insertTextFormat 2}]
    []
    nil
    nil
    true)
  ;; without snippetSupport the item inserts its label verbatim
  (check "(|)"
    (fn [completions]
      (let [item (accumulate [found nil _ c (ipairs completions.items) &until found]
                   (if (= c.label :fn) c))]
        (faith.= nil item.insertText)
        (faith.= nil item.insertTextFormat)))
    [])
  nil)

(fn write-file! [path contents]
  (with-open [file (assert (io.open path "w"))]
    (file:write contents)))

(fn make-module-tree []
  (let [dir (os.tmpname)]
    (os.remove dir)
    (os.execute (.. "mkdir -p \"" dir "/nested\" \"" dir "/pkg/sub\" \"" dir "/mod\" \"" dir "/fnl\""
                    " \"" dir "/lua-pkg\" \"" dir "/lua-tree\""))
    (write-file! (.. dir "/top.fnl") "{}")
    (write-file! (.. dir "/nested/deep.fnl") "(module-deep)\n")
    (write-file! (.. dir "/pkg/init.fnl") "{}")
    (write-file! (.. dir "/pkg/helper.fnl") "{}")
    (write-file! (.. dir "/pkg/sub/deep.fnl") "{}")
    (write-file! (.. dir "/json.fnl") "{}")
    (write-file! (.. dir "/mod/util.fnl") "{}")
    (write-file! (.. dir "/mod/lua-util.lua") "return {}\n")
    ;; a nested duplicate: the canonical `json` must win over `fnl.json`
    (write-file! (.. dir "/fnl/json.fnl") "{}")
    (write-file! (.. dir "/lua-mod.lua") "local answer = 42\nreturn { answer = answer }\n")
    (write-file! (.. dir "/lua-pkg/init.lua") "return {}\n")
    (write-file! (.. dir "/lua-pkg/helper.lua") "return {}\n")
    (write-file! (.. dir "/lua-tree/child.lua") "return {}\n")
    dir))

(fn module-docs? [check]
  (fn [docs]
    (and (= :markdown docs.kind) (check docs.value))))

(fn docs-contains? [substring]
  (fn [value]
    (not= nil (string.find value substring 1 true))))

(fn test-require []
  (let [dir (make-module-tree)
        config {:fennel-path (.. dir "/?.fnl;" dir "/?/init.fnl")
                :package-path (.. dir "/?.lua;" dir "/?/init.lua")}]
    (check "(require :|)"
      [{:label "top" :kind kinds.File :insertText ":top"}
       {:label "nested" :kind kinds.Folder :insertText ":nested"
        :documentation (module-docs? (docs-contains? "/nested"))}
       {:label "pkg" :kind kinds.File :insertText ":pkg"}
       {:label "lua-mod" :kind kinds.File :insertText ":lua-mod"}
       {:label "lua-pkg" :kind kinds.File :insertText ":lua-pkg"}
       {:label "lua-tree" :kind kinds.Folder :insertText ":lua-tree"}]
      ["nested.deep" "pkg.helper" "pkg.sub.deep" "lua-pkg.helper"]
      nil
      config)
    (check "(require :ne|)"
      [{:label "nested"
        :kind kinds.Folder
        :insertText ":nested"
        :textEdit #(and (= ":nested" $.newText)
                        (= 9 $.range.start.character)
                        (= 12 $.range.end.character))}]
      []
      nil
      config)
    (check "(require :nested.|)"
      [{:label "nested.deep"
        :kind kinds.File
        :insertText ":nested.deep"
        :textEdit #(and (= ":nested.deep" $.newText)
                        (= 9 $.range.start.character)
                        (= 17 $.range.end.character))
        :documentation (module-docs? #(and (string.find $ "/nested/deep.fnl" 1 true)
                                           (string.find $ "\n\n---\n\n```fennel\n(module-deep)\n" 1 true)))}]
      []
      nil
      config)
    (check "(require :pkg.|)"
      [{:label "pkg.helper" :kind kinds.File :insertText ":pkg.helper"}
       {:label "pkg.sub" :kind kinds.Folder :insertText ":pkg.sub"}]
      ["pkg.sub.deep" "pkg"]
      nil
      config)
    (check "(require :lua-pkg.|)"
      [{:label "lua-pkg.helper"
        :kind kinds.File
        :insertText ":lua-pkg.helper"
        :documentation (module-docs? #(and (string.find $ "/lua-pkg/helper.lua" 1 true)
                                           (string.find $ "\n\n---\n\n```lua\nreturn {}\n" 1 true)))}]
      []
      nil
      config)
    (check "(require :nested.|)"
      [{:label "nested.deep"
        :kind kinds.File
        :documentation (module-docs? (docs-contains? "```fennel\n(module-deep)"))}]
      []
      true
      config)
    (check "(require \"|\")"
      [{:label "top" :kind kinds.File :insertText "\"top"}]
      []
      nil
      config)
    ;; strings outside require don't offer modules
    (check "(print :|)"
      []
      ["top" "nested" "pkg" "nested.deep"]
      nil
      config)
    (os.execute (.. "rm -rf \"" dir "\"")))
  nil)

(fn test-metatable-index []
  (check "(local proto {:alpha 1})\n(local t (setmetatable {} {:__index proto}))\nt.|"
    [{:label "t.alpha" :kind kinds.Field}]
    [])
  nil)

(fn auto-import-item [completions label]
  (let [items (or completions.items completions)]
    (accumulate [found nil _ item (ipairs items) &until found]
      (if (and (= item.label label) item.additionalTextEdits)
          item))))

(fn test-auto-import []
  (let [dir (make-module-tree)
        config {:fennel-path (.. dir "/?.fnl;" dir "/?/init.fnl")
                :package-path (.. dir "/?.lua;" dir "/?/init.lua")}
        path-config (fn [extra]
                      (let [result (collect [k v (pairs config)] k v)]
                        (each [k v (pairs extra)]
                          (tset result k v))
                        result))]
    ;; a matching module name gets an import at the top of the file
    (check "(local x 1)\njs|"
      (fn [completions]
        (let [item (auto-import-item completions "json")]
          (faith.is item)
          (faith.= "(require :json)" item.detail)
          (faith.= "(local json (require :json))\n"
                   (. item.additionalTextEdits 1 :newText))
          (faith.= {:line 0 :character 0}
                   (. item.additionalTextEdits 1 :range :start))))
      []
      nil
      config)
    ;; dotted modules bind their last segment
    (check "(local x 1)\nut|"
      (fn [completions]
        (let [item (auto-import-item completions "util")]
          (faith.is item)
          (faith.= "(local util (require :mod.util))\n"
                   (. item.additionalTextEdits 1 :newText))))
      []
      nil
      config)
    ;; an existing import or local suppresses the item
    (check "(local json (require :json))\njs|"
      (fn [completions]
        (faith.= nil (auto-import-item completions "json")))
      []
      nil
      config)
    (check "(local json {})\njs|"
      (fn [completions]
        (faith.= nil (auto-import-item completions "json")))
      []
      nil
      config)
    ;; the option can disable the feature
    (check "(local x 1)\njs|"
      (fn [completions]
        (faith.= nil (auto-import-item completions "json")))
      []
      nil
      (path-config {:auto-import false}))
    ;; macro files need import-macros, not require
    (check ";; fennel-ls: macro-file\n(local x 1)\njs|"
      (fn [completions]
        (faith.= nil (auto-import-item completions "json")))
      []
      nil
      config)
    ;; call position is auto-imported too
    (check "(js|)"
      (fn [completions]
        (let [item (auto-import-item completions "json")]
          (faith.is item)
          (faith.= "(local json (require :json))\n"
                   (. item.additionalTextEdits 1 :newText))))
      []
      nil
      config)
    ;; leading comments stay above the inserted import
    (check ";; header\n(local x 1)\njs|"
      (fn [completions]
        (faith.= {:line 1 :character 0}
                 (. (auto-import-item completions "json")
                    :additionalTextEdits 1 :range :start)))
      []
      nil
      config)
    ;; lua modules are auto-imported, synthetic folders are not
    (check "(local x 1)\nlua|"
      (fn [completions]
        (faith.is (auto-import-item completions "lua-mod"))
        (faith.= nil (auto-import-item completions "lua-tree")))
      []
      nil
      config)
    (os.execute (.. "rm -rf \"" dir "\"")))
  nil)

(fn test-scope-visibility []
  (check "(local early 1)\n|\n(local late 2)"
    [:early]
    [:late])
  (check "(let [inner 1]\n  |)\n(local outer 2)"
    [:inner]
    [:outer])
  (check "(fn recursive [n] n)\n(|)"
    [:recursive]
    [])
  nil)

{: test-basic
 : test-builtin
 : test-local-in-macro
 : test-field
 : test-field-access
 : test-bare-symbol-completion
 : test-docset-returns
 : test-docs
 : test-module
 : test-destructure
 : test-destructure-keys
 : test-macro-module-fields
 : test-string-field
 : test-snippets
 : test-require
 : test-metatable-index
 : test-auto-import
 : test-scope-visibility
 : test-no-completion
 : test-compiler-env
 : test-sym-ending-in-delimiter}
