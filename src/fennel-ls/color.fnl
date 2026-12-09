"Color
Exposes the color arguments of LÖVE calls as LSP colors, and turns an edited
color back into a text edit.

Numbers carry no source position in the Fennel AST, so the argument ranges are
recovered from the source text between the head symbol and the closing paren.
Only calls whose arguments are all numeric literals are reported."

(local fennel (require :fennel))
(local utils (require :fennel-ls.utils))
(local compiler (require :fennel-ls.compiler))

(local color-setters
  {"love.graphics.setColor" true
   "love.graphics.setBackgroundColor" true})

(fn clamp [n]
  (math.max 0 (math.min 1 n)))

(fn numeric-byte-spans [file start end]
  "Return the byte spans of the non-comment tokens between `start` and `end`.
   The caller has already checked that every argument is a number."
  (let [text (file.text:sub start end)
        spans []
        len (length text)]
    (var i 1)
    (while (<= i len)
      (let [char (text:sub i i)]
        (if (char:match "^%s$")
            (set i (+ i 1))
            (= char ";")
            (let [newline (text:find "\n" i true)]
              (set i (if newline (+ newline 1) (+ len 1))))
            (let [stop (or (text:find "[%s,;)]" i) (+ len 1))]
              (table.insert spans
                {:start (+ start i -1)
                 :end (+ start stop -2)
                 :text (text:sub i (- stop 1))})
              (set i stop)))))
    spans))

(fn call-color [server file form]
  "Return `{:range :color :argc}` when `form` is a color setter call with three
   or four numeric arguments."
  (let [head (. form 1)
        name (and (fennel.sym? head) (tostring head))]
    (when (and name (. color-setters name))
      (let [argc (- (length form) 1)]
        (when (and (>= argc 3) (<= argc 4))
          (let [numbers (fcollect [i 2 (length form)] (. form i))
                numeric? (accumulate [ok true _ value (ipairs numbers) &until (not ok)]
                           (= :number (type value)))]
            (when numeric?
              (let [head-start (utils.get-ast-info head :bytestart)
                    form-end (utils.get-ast-info form :byteend)]
                (when (and head-start form-end)
                  (let [spans (numeric-byte-spans file
                                                  (+ head-start (length name))
                                                  (- form-end 1))]
                    (when (and (= argc (length spans))
                               (accumulate [ok true _ span (ipairs spans) &until (not ok)]
                                 (not= nil (tonumber span.text))))
                      {:range {:start (utils.byte->position file.text
                                                            (. spans 1 :start)
                                                            server.position-encoding)
                               :end (utils.byte->position file.text
                                                          (+ (. spans (length spans) :end) 1)
                                                          server.position-encoding)}
                       :color {:red (clamp (. numbers 1))
                               :green (clamp (. numbers 2))
                               :blue (clamp (. numbers 3))
                               :alpha (clamp (or (. numbers 4) 1))}
                       :argc argc})))))))))))

(λ document-color [server file]
  "Return every color literal in `file` as LSP ColorInformation."
  (compiler.compile server file)
  (let [result []]
    (each [form _ (pairs file.calls)]
      (case (call-color server file form)
        info (table.insert result {:range info.range :color info.color})))
    result))

(fn pos<= [a b]
  (or (< a.line b.line)
      (and (= a.line b.line) (<= a.character b.character))))

(fn overlap? [a b]
  (and (pos<= a.start b.end) (pos<= b.start a.end)))

(fn format-number [n]
  (-> (string.format "%.3f" n)
      (: :gsub "0+$" "")
      (: :gsub "%.$" "")))

(λ color-presentations [server file range color]
  "Return a presentation that rewrites the matched call's color arguments with
   the values the user picked."
  (compiler.compile server file)
  (let [result []]
    (each [form _ (pairs file.calls)]
      (case (call-color server file form)
        info (when (overlap? info.range range)
               (let [red (format-number (or color.red 0))
                     green (format-number (or color.green 0))
                     blue (format-number (or color.blue 0))
                     alpha (format-number (or color.alpha 1))
                     new-text (if (= info.argc 4)
                                  (.. red " " green " " blue " " alpha)
                                  (.. red " " green " " blue))]
                 (table.insert result
                   {:label (if (= info.argc 4)
                              (.. "rgba(" red ", " green ", " blue ", " alpha ")")
                              (.. "rgb(" red ", " green ", " blue ")"))
                    :textEdit {:range info.range :newText new-text}})))))
    result))

{: document-color
 : color-presentations}
