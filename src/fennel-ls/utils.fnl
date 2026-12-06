"Util
A collection of utility functions. Many of these convert data between a
Language-Server-Protocol representation and a Lua representation.
These functions are all pure functions, which makes me happy."

(local version "0.2.6-dev")

(λ next-line [str ?from]
  "Find the start of the next line from a given byte offset, or from the start of the string."
  (let [from (or ?from 1)]
    (case (str:find "[\r\n]" from)
      i (+ i (length (str:match "\r?\n?" i)))
      nil nil)))

(λ next-lines [str nlines ?from]
  "Find the start of the next line from a given byte offset, or from the start of the string."
  (faccumulate [from (or ?from 1)
                _ 1 nlines]
    (next-line str from)))

(fn utf [byte]
  "returns the number of (utf8) bytes, and (utf-16) code units from the first byte of a character"
  (if
    (<= 0x00 byte 0x80)
    (values 1 1)
    (<= 0xC0 byte 0xDF)
    (values 2 1)
    (<= 0xE0 byte 0xEF)
    (values 3 1)
    (<= 0xF0 byte 0xF7)
    (values 4 2)
    (error :utf8-error)))

(fn byte->unit16 [str byte]
  "convert from normal units to utf16 garbage"
  (let [unit8 byte]
    (var o8 0)
    (var o16 0)
    (while (< o8 unit8)
      (let [(a8 a16) (utf (str:byte (+ 1 o8)))]
        (set o8 (+ o8 a8))
        (set o16 (+ o16 a16))))
    (if (= o8 unit8)
      o16
      (error :utf8-error))))


(fn unit16->byte [str unit16]
  "convert from utf16 garbage to normal units"
  (var o8 0)
  (var o16 0)
  (while (< o16 unit16)
    (let [(a8 a16) (utf (str:byte (+ 1 o8)))]
      (set o8 (+ o8 a8))
      (set o16 (+ o16 a16))))
  (if (= o16 unit16)
    o8
    (error :utf8-error)))

(λ pos->position [str line character encoding]
  (case encoding
    :utf-8 {: line : character}
    :utf-16 (let [pos (next-lines str line)]
              {: line
               :character (byte->unit16 (str:sub pos) character)})
    _ (error (.. "unknown encoding: " encoding))))

(λ byte->position [str byte encoding]
  "take a 1-indexed byte, and convert it to an LSP position based on the given encoding"
  (var line 0)
  (var pos 1)
  (while (let [npos (next-line str pos)]
           (when (and npos (<= npos byte))
             (set pos npos)
             (set line (+ line 1))
             true)))
  (case encoding
    :utf-8 {: line :character (- byte pos)}
    :utf-16 {: line :character (byte->unit16 (str:sub pos) (- byte pos))}
    _ (error (.. "unknown encoding: " encoding))))

(λ byte->character [str byte encoding]
  (case encoding
    :utf-8 byte
    :utf-16 (byte->unit16 str byte)
    _ (error (.. "unknown encoding: " encoding))))

(λ position->byte [str {: line : character} encoding]
  "take an LSP position and convert it to a 1-indexed byte based on the given encoding"
  (let [pos (next-lines str line)]
    (assert pos :bad-pos)
    (case encoding
      :utf-8 (+ pos character)
      :utf-16 (+ pos (unit16->byte (str:sub pos) character))
      _ (error (.. "unknown encoding: " encoding)))))

(λ endswith [str post]
  (let [len (length post)]
    (or (= post "")
        (= post (str:sub (- len))))))

(λ replace [text start-position end-position replacement encoding]
  "Replaces a range of text with a replacement, using the protocol's definition of range."
  (let [start (position->byte text start-position encoding)
        end   (position->byte text end-position   encoding)]
    (..
      (text:sub 1 (- start 1))
      replacement
      (text:sub end))))

(λ apply-changes [initial-text changes encoding]
  "Takes a list of Language-Server-Protocol `contentChanges` and applies them to a piece of text."
  (accumulate
    [contents initial-text
     _ change (ipairs changes)]
    (case change
      ;; Handle a change
      {:range {: start : end} : text}
      (replace contents start end text encoding)
      ;; A replacement of the entire body
      {: text}
      text)))

(λ apply-edits [initial-text edits encoding]
  "Takes a list of Language-Server-Protocol `TextEdit` or `AnnotatedTextEdit` and applies them to a piece of text."
  (accumulate
    [contents initial-text
     _ edit (ipairs edits)]
    (case edit
      ;; Handle a change
      {:range {: start : end} : newText}
      (replace contents start end newText encoding))))

(λ get-ast-info [ast info]
  "gets `info` from ast if possible"
  (if (= :number (type ast))
    nil
    ;; find a given key of info from an AST object
    (or (?. (getmetatable ast) info)
        (?. ast info))))

(fn multi-sym-split [symbol ?offset]
  (local symbol (tostring symbol))
  (if (or (symbol:find "^%.")
          (= symbol ":")
          (= symbol "?."))
    [symbol]
    (let [offset (or ?offset (length symbol))
          next-separator (or (symbol:find ".[.:]" offset)
                             (length symbol))
          symbol (symbol:sub 1 next-separator)
          parts (icollect [word (symbol:gmatch "[^.:]+")]
                  word)]
      (if (symbol:match "[.:]+$")
          (tset parts (length parts)
                (.. (. parts (length parts)) (symbol:match "[.:]+$"))))
      parts)))

(fn multi-sym-base [symbol]
  (local symbol (tostring symbol))
  (if (or (= symbol ".")
          (= symbol "..")
          (= symbol "...")
          (= symbol ":")
          (= symbol "?."))
    symbol
    (pick-values 1 (symbol:match "[^.:]*"))))

(λ uniq-by [list key-fn]
  (let [seen {}]
    (icollect [_ new-item (ipairs list)]
      (let [key (key-fn new-item)]
        (when (not (. seen key))
          (tset seen key true)
          new-item)))))

(local path-sep (package.config:sub 1 1))

(λ absolute-path? [path]
  (or
    ;; windows
    (-> path
     (: :sub 2 3)
     (: :match ":\\"))
    ;; modern society
    (= (path:sub 1 1) "/")))

(λ path-join [path suffix]
  (if (absolute-path? suffix) suffix
      (= path "") suffix
      (let [;; ensure trailing slash
            ;; we need to limit to 1 replacement because old
            ;; versions of lua can match the pattern twice.
            clean-path (path:gsub "[\\/]?$" path-sep 1)
            clean-suffix (if (or (= (suffix:sub 1 2) "./")
                                 (= (suffix:sub 1 2) ".\\"))
                             (suffix:sub 3)
                             suffix)]
        (.. clean-path clean-suffix))))

(fn valid-sym-field? [str]
  (and (= :string (type str))
       (not (str:find "[^!#$%&*+/0-9<=>?A-Z\\^_a-z|\128-\255-]"))))

(fn find [t x ?k]
  (match (next t ?k) (k x) k (k y_) (find t x k)))

{: version
 : pos->position
 : byte->position
 : byte->character
 : position->byte
 : apply-changes
 : apply-edits
 : multi-sym-split
 : multi-sym-base
 : get-ast-info
 : uniq-by
 : absolute-path?
 : path-join
 : path-sep
 : endswith
 : find
 : valid-sym-field?}
