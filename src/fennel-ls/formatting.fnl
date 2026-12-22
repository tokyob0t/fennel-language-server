"Formatting
Delegates whole-document formatting to an external command (fnlfmt by
default). The command is opt-in through `.flsproject.json`, and any failure
(disabled, missing binary, non-zero exit) returns nil so the editor keeps the
buffer untouched."

(local utils (require :fennel-ls.utils))

(fn shell-quote [str]
  (.. "\"" (str:gsub "\"" "\\\"") "\""))

(fn command-succeeded? [status]
  (or (= true status) (= 0 status)))

(fn run-command [command text]
  "Pipe `text` through `command`. Returns its stdout, or nil when it fails."
  (let [input (os.tmpname)
        output (os.tmpname)
        errors (os.tmpname)
        handle (io.open input "w")]
    (if (not handle)
        (do
          (os.remove input)
          (os.remove output)
          (os.remove errors)
          nil)
        (do
          (handle:write text)
          (handle:close)
          (let [status (os.execute (.. command
                                       " < " (shell-quote input)
                                       " > " (shell-quote output)
                                       " 2> " (shell-quote errors)))
                formatted (when (command-succeeded? status)
                            (let [out (io.open output "r")]
                              (when out
                                (let [text (out:read :*a)]
                                  (out:close)
                                  text))))]
            (os.remove input)
            (os.remove output)
            (os.remove errors)
            formatted)))))

(λ format [server file]
  (when server.configuration.fnlfmt
    (case (run-command server.configuration.fnlfmt-command file.text)
      formatted
      [{:range {:start {:line 0 :character 0}
                :end (utils.byte->position file.text
                                           (+ (length file.text) 1)
                                           server.position-encoding)}
        :newText formatted}])))

{: format}
