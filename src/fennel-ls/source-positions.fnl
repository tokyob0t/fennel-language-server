"Source positions
Recover top-level argument spans from source text. Numbers and strings have no
source position in the Fennel AST, so call argument boundaries are reconstructed
from the text between the head and the closing paren."

(local utils (require :fennel-ls.utils))

(fn argument-spans [file call]
  "Byte spans of the top-level arguments of `call`, or nil when the source
   cannot be split reliably."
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

(fn argument-index [file call byte]
  "The 0-based active argument index for `byte`, or nil when the call's source
   cannot be split into the expected number of arguments."
  (let [spans (argument-spans file call)
        nargs (- (length call) 1)
        head (. call 1)
        head-end (utils.get-ast-info head :byteend)]
    (when (and spans (= (length spans) nargs))
      (if (and (= 0 (length spans))
               head-end
               (<= byte (+ head-end 1)))
          nil
          (let [index (accumulate [index nil i span (ipairs spans) &until index]
                        (when (<= byte (+ span.end 1))
                          (- i 1)))
                head-name (tostring (. call 1))
                last-index (or index (length spans))
                last-argument? (and (= last-index (length spans))
                                    (or (= head-name "fn")
                                        (= head-name "lambda")
                                        (= head-name "λ")
                                        (= head-name "let")))]
            (if last-argument?
                (math.max 0 (- (length spans) 1))
                last-index))))))

{: argument-spans
 : argument-index}
