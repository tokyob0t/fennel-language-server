"Inlay hints
Render argument names at call sites using the `fnl/arglist` metadata that
functions, macros, and docsets already carry."

(local fennel (require :fennel))
(local utils (require :fennel-ls.utils))
(local source-positions (require :fennel-ls.source-positions))
(local analyzer (require :fennel-ls.analyzer))
(local navigate (require :fennel-ls.navigate))
(local compiler (require :fennel-ls.compiler))
(local {:scopes {:global {:specials SPECIALS :macros MACROS}}} (require :fennel.compiler))

(fn special-call? [_file call]
  (let [head (. call 1)]
    (and (fennel.sym? head)
         (let [name (tostring head)]
           (or (. SPECIALS name) (. MACROS name))))))

(fn arglist-names [arglist]
  (when (= :table (type arglist))
    (let [names []]
      (each [_ arg (ipairs arglist)]
        (let [raw (if (or (fennel.sym? arg) (= :string (type arg)))
                      (tostring arg))
              name (and raw (raw:gsub "^%?" ""))]
          (when (and name
                     (not (name:find "[%s{}]"))
                     (not= name "...")
                     (not (name:find "^&")))
            (table.insert names name))))
      names)))

(fn method-call-info [server file call]
  "Resolve the method called by `(obj:method ...)` or `(: obj :method ...)`.
   The returned `span-start` is the first argument span that belongs to the
   method's parameters."
  (let [head (. call 1)
        head-name (and (fennel.sym? head) (tostring head))]
    (if (and head-name (string.find head-name ":" 1 true))
        {:definition (analyzer.find-definition server file head)
         :span-start 1
         :self? true}
        (and (= head-name ":")
             (>= (length call) 3)
             (fennel.sym? (. call 2))
             (= :string (type (. call 3))))
        (let [object (. call 2)
              method (. call 3)]
          {:definition (analyzer.search server file object
                                        {:stop-early? false}
                                        {:stack [method]})
           :span-start 3
           :self? true}))))

(fn call-hints [server file call range-start range-end]
  (let [head (. call 1)
        call-start (utils.get-ast-info call :bytestart)
        call-end (utils.get-ast-info call :byteend)
        method-info (method-call-info server file call)
        definition (or (?. method-info :definition)
                       (and (not (special-call? file call))
                            (analyzer.find-definition server file head)))]
    (when (and definition
               call-start call-end
               (<= call-start range-end)
               (>= call-end range-start))
      (let [metadata (navigate.getmetadata server definition)
            names (arglist-names (?. metadata :fnl/arglist))
            spans (source-positions.argument-spans file call)
            span-start (or (?. method-info :span-start) 1)]
        (when (and names spans (= (length spans) (- (length call) 1)))
          ;; an explicit `self` in the arglist is implicit in method calls
          (let [offset (if (and (?. method-info :self?) (= "self" (. names 1)))
                           1
                           0)
                hints []]
            (each [i span (ipairs spans)]
              (when (>= i span-start)
                (let [name (. names (+ (- i span-start) 1 offset))]
                  (when (and name
                             (not= name "...")
                             (<= span.start range-end)
                             (>= span.end range-start))
                    (table.insert hints
                      {:position (utils.byte->position file.text
                                                        span.start
                                                        server.position-encoding)
                       :label (.. name ":")
                       :kind 2
                       :paddingRight true})))))
            hints))))))

(λ inlay-hints [server file range]
  (compiler.compile server file)
  (let [range-start (utils.position->byte file.text range.start server.position-encoding)
        range-end (utils.position->byte file.text range.end server.position-encoding)
        hints []
        seen {}]
    (each [call _ (pairs file.calls)]
      (when (not (. seen call))
        (set (. seen call) true)
        (each [_ hint (ipairs (or (call-hints server file call range-start range-end) []))]
          (table.insert hints hint))))
    (each [call _ (pairs file.macro-calls)]
      (when (not (. seen call))
        (set (. seen call) true)
        (each [_ hint (ipairs (or (call-hints server file call range-start range-end) []))]
          (table.insert hints hint))))
    (table.sort hints
      (fn [a b]
        (or (< a.position.line b.position.line)
            (and (= a.position.line b.position.line)
                 (< a.position.character b.position.character)))))
    hints))

{: inlay-hints}
