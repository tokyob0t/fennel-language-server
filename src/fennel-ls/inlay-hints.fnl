"Inlay hints
Render argument names at call sites using the `fnl/arglist` metadata that
functions, macros, and docsets already carry."

(local fennel (require :fennel))
(local utils (require :fennel-ls.utils))
(local analyzer (require :fennel-ls.analyzer))
(local navigate (require :fennel-ls.navigate))
(local compiler (require :fennel-ls.compiler))
(local {:scopes {:global {:specials SPECIALS :macros MACROS}}} (require :fennel.compiler))

(fn argument-spans [file call]
  "Byte spans of the top-level arguments of `call`, or nil when the source
   cannot be split reliably. Numbers and strings carry no source position, so
   the spans are recovered from the text between the head and the closing
   paren."
  (let [head (. call 1)
        start (utils.get-ast-info head :byteend)
        stop (utils.get-ast-info call :byteend)]
    (when (and start stop)
      (let [text (file.text:sub (+ start 1) (- stop 1))
            spans []
            len (length text)]
        (var i 1)
        (var depth 0)
        (var arg-start nil)
        (var in-string? false)
        (var escaped? false)
        (fn finish [end]
          (when arg-start
            (table.insert spans {:start (+ start arg-start)
                                 :end (+ start end)})
            (set arg-start nil)))
        (while (<= i len)
          (let [char (text:sub i i)]
            (if in-string?
                (if escaped?
                    (set escaped? false)
                    (= char "\\")
                    (set escaped? true)
                    (= char "\"")
                    (set in-string? false))
                (= char "\"")
                (do (when (not arg-start) (set arg-start i))
                    (set in-string? true))
                (= char ";")
                (let [newline (text:find "\n" i true)]
                  (finish (- i 1))
                  (set i (if newline (+ newline 1) (+ len 1))))
                (char:match "^%s$")
                (when (= depth 0)
                  (finish (- i 1)))
                (char:match "^[%(%[{]$")
                (do (when (not arg-start) (set arg-start i))
                    (set depth (+ depth 1)))
                (char:match "^[%%)%]}]$")
                (set depth (math.max 0 (- depth 1)))
                (when (not arg-start)
                  (set arg-start i))))
          (set i (+ i 1)))
        (finish len)
        spans))))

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
            spans (argument-spans file call)]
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
