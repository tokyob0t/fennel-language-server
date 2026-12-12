"Message
Here are all the message constructor helpers for the various
LSP and JSON-RPC responses that may need to be sent to the client.

This module is responsible for any tables that need to correlate 1:1 with the
LSP json objects."

(local fennel (require :fennel))
(local utils (require :fennel-ls.utils))
(local json (require :dkjson))

(λ nullify [?value]
   (case ?value
     nil json.null
     v v))

(local error-codes
  {;; JSON-RPC errors
   :ParseError     -32700
   :InvalidRequest -32600
   :MethodNotFound -32601
   :InvalidParams  -32602
   :InternalError  -32603
   ;; LSP errors
   :ServerNotInitialized -32002
   :UnknownErrorCode     -32001
   :RequestFailed        -32803 ;; when the server has no excuse for failure
   :ServerCancelled      -32802
   :ContentModified      -32801 ;; I don't think this one is useful unless we do async things
   :RequestCancelled     -32800}) ;; I don't think I'm going to even support cancelling things, that sounds like a pain

(local severity
  {:ERROR 1
   :WARN 2
   :INFO 3
   :HINT 4})

(local severity->string
  ;; Transforming the `severity` table into
  ;; `{severity-code printable-string ...}`
  (collect [k v (pairs severity)]
    v (case k
        :WARN :warning
        _ (string.lower k))))

(local symbol-kind
  {:File 1 :Module 2 :Namespace 3 :Package 4 :Class 5 :Method 6 :Property 7
   :Field 8 :Constructor 9 :Enum 10 :Interface 11 :Function 12 :Variable 13
   :Constant 14 :String 15 :Number 16 :Boolean 17 :Array 18 :Object 19 :Key 20
   :Null 21 :EnumMember 22 :Struct 23 :Event 24 :Operator 25 :TypeParameter 26})

(λ create-error [code ?message ?id ?data]
  {:jsonrpc "2.0"
   :id ?id
   :error {:code (or (. error-codes code) code)
           :data ?data
           :message (or ?message "unknown error")}})

(λ create-request [id method ?params]
  {:jsonrpc "2.0"
   : id
   : method
   :params ?params})

(λ create-notification [method ?params]
  {:jsonrpc "2.0"
   : method
   :params ?params})

(λ create-response [id ?result]
  {:jsonrpc "2.0"
   : id
   :result (nullify ?result)})

(local unknown-range {:start {:line 0 :character 0}
                      :end {:line 0 :character 0}})

(λ ast->range [server file ?ast]
  (case (fennel.ast-source ?ast)
    {: bytestart : byteend} {:start (utils.byte->position file.text bytestart
                                                          server.position-encoding)
                             :end   (utils.byte->position file.text (+ byteend 1)
                                                          server.position-encoding)}))

(λ diagnostic->code-action [_server {: uri} diagnostic ?kind]
  (case-try diagnostic.fix
    fix (fix)
    {: title : changes} {: title
                         :kind ?kind
                         :diagnostics [diagnostic]
                         :edit {:changes {uri changes}}}))

(λ call->signature-help [_server _file _call signature active-parameter]
  "Format a signature response, keeping `activeParameter` inside the declared
   parameters. Negative values mean the cursor is before the first argument,
   and a signature without parameters has no active parameter at all."
  (let [params-count (length signature.parameters)]
    {:signatures [signature]
     :activeSignature 0 ; we only ever have one signature
     :activeParameter (when (and active-parameter
                                 (< -1 active-parameter)
                                 (< 0 params-count))
                        (math.min active-parameter (- params-count 1)))}))

(λ multisym->range [server file ast n]
  (let [spl (utils.multi-sym-split ast)]
    (case (values (utils.get-ast-info ast :bytestart)
                  (utils.get-ast-info ast :byteend))
      (bytestart byteend)
      (let [bytesubstart (faccumulate [b bytestart
                                       i 1 (- n 1)]
                           (+ b (length (. spl i)) 1))
            bytesubend (faccumulate [b byteend
                                     i (+ n 1) (length spl)]
                         (- b (length (. spl i)) 1))]
        {:start (utils.byte->position file.text bytesubstart server.position-encoding)
         :end   (utils.byte->position file.text (+ bytesubend 1) server.position-encoding)}))))

(λ range-and-uri [server {: uri &as file} ?ast]
  "if possible, returns the location of a symbol"
  (case (ast->range server file ?ast)
    range {: range : uri}))

(λ diagnostics [file]
  (create-notification
    "textDocument/publishDiagnostics"
    {:uri file.uri
     :diagnostics file.diagnostics}))

(λ show-message [message msg-type]
  (create-notification
    "window/showMessage"
    {:type (. severity msg-type)
     : message}))

(λ definition->symbol-kind [definition]
  (let [def definition.definition]
    (if (fennel.list? def)
      (let [head (. def 1)]
        (if (or (fennel.sym? head :fn)
                (fennel.sym? head :lambda)
                (fennel.sym? head :λ))
          symbol-kind.Function
          symbol-kind.Variable))
      symbol-kind.Variable)))

(λ position< [a b]
  (or (< a.line b.line)
      (and (= a.line b.line) (< a.character b.character))))

(λ position<= [a b]
  (or (< a.line b.line)
      (and (= a.line b.line) (<= a.character b.character))))

(λ range-contains? [outer inner]
  (and (position<= outer.start inner.start)
       (position<= inner.end outer.end)))

(λ range-strictly-contains? [outer inner]
  (and (range-contains? outer inner)
       (not (and (= outer.start.line inner.start.line)
                 (= outer.start.character inner.start.character)
                 (= outer.end.line inner.end.line)
                 (= outer.end.character inner.end.character)))))

(λ ast-contains? [outer inner]
  (let [outer-start (utils.get-ast-info outer :bytestart)
        outer-end (utils.get-ast-info outer :byteend)
        inner-start (utils.get-ast-info inner :bytestart)
        inner-end (utils.get-ast-info inner :byteend)]
    (and outer-start outer-end inner-start inner-end
         (<= outer-start inner-start)
         (<= inner-end outer-end))))

(λ find-enclosing-form [file ast]
  "Find the innermost list that contains `ast` in the source."
  (var found nil)
  (fn walk [form]
    (when (and (fennel.list? form) (ast-contains? form ast))
      (set found form)
      (each [_ child (ipairs form)]
        (walk child))))
  (each [_ form (ipairs file.ast)]
    (walk form))
  found)

(λ definition->range [server file definition]
  "The whole form that defines the symbol, falling back to the binding itself
   for definitions without source (function arguments, for example)."
  (let [binding-range (ast->range server file definition.binding)
        form (if (and (= :table (type definition.definition))
                      (= :fn-arg definition.definition.type))
                 nil
                 (find-enclosing-form file definition.binding))]
    (or (and form (ast->range server file form))
        binding-range)))

(λ nest-document-symbols [symbols]
  "Nest symbols that are inside another symbol's range, so clients receive a
   tree whose siblings do not overlap."
  (table.sort symbols
    (fn [a b]
      (let [as a.range.start
            bs b.range.start]
        (if (= as.line bs.line)
            (if (= as.character bs.character)
                (position< b.range.end a.range.end)
                (< as.character bs.character))
            (< as.line bs.line)))))
  (let [roots []
        stack []]
    (each [_ symbol (ipairs symbols)]
      (while (and (> (length stack) 0)
                  (not (range-strictly-contains? (. stack (length stack) :range)
                                                 symbol.range)))
        (table.remove stack))
      (if (= 0 (length stack))
          (table.insert roots symbol)
          (let [parent (. stack (length stack))]
            (set parent.children (or parent.children []))
            (table.insert parent.children symbol)))
      (table.insert stack symbol))
    roots))

(λ document-symbol-format [server file symbols]
  (let [symbols (icollect [_ {: symbol : definition} (ipairs symbols)]
                 (let [name (tostring symbol)
                       kind (definition->symbol-kind definition)
                       selection-range (ast->range server file definition.binding)
                       range (definition->range server file definition)]
                   (when range
                     {: name
                      : kind
                      : range
                      :selectionRange (or selection-range range)})))]
    (nest-document-symbols symbols)))

{: create-notification
 : create-request
 : create-response
 : create-error
 : ast->range
 : diagnostic->code-action
 : call->signature-help
 : multisym->range
 : range-and-uri
 : diagnostics
 : severity
 : severity->string
 : show-message
 : unknown-range
 : document-symbol-format
 : symbol-kind}
