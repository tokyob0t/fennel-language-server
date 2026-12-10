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

(fn call-hints [server file call range-start range-end]
  (let [head (. call 1)
        call-start (utils.get-ast-info call :bytestart)
        call-end (utils.get-ast-info call :byteend)]
    (when (and (fennel.sym? head)
               call-start call-end
               (<= call-start range-end)
               (>= call-end range-start)
               (not (special-call? file call)))
      (let [definition (analyzer.find-definition server file head)
            metadata (and definition (navigate.getmetadata server definition))
            names (arglist-names (?. metadata :fnl/arglist))
            spans (source-positions.argument-spans file call)]
        (when (and names spans (= (length spans) (- (length call) 1)))
          ;; an explicit `self` in the arglist is implicit in `(obj:method)`
          (let [method? (not= nil (string.find (tostring head) ":" 1 true))
                offset (if (and method? (= "self" (. names 1))) 1 0)
                hints []]
            (each [i span (ipairs spans)]
              (let [name (. names (+ i offset))]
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
                     :paddingRight true}))))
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
