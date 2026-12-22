(local faith (require :faith))
(local json (require :dkjson))
(local utils (require :fennel-ls.utils))
(local {: create-client} (require :test.utils))

(fn make-command [script]
  "Write an executable shell script and return its path."
  (let [path (.. (os.tmpname) ".sh")]
    (with-open [file (assert (io.open path "w"))]
      (file:write "#!/bin/sh\n" script "\n"))
    (os.execute (.. "chmod +x " path))
    path))

(fn test-format []
  (let [command (make-command "cat")
        {: client : uri : text} (create-client "(local x 1)"
                                               nil
                                               {:fnlfmt true
                                                :fnlfmt-command command})
        [{: result}] (client:formatting uri)]
    (faith.= 1 (length result))
    (let [edit (. result 1)]
      (faith.= {:start {:line 0 :character 0}
                :end (utils.byte->position text (+ (length text) 1) :utf-8)}
               edit.range)
      (faith.= "(local x 1)" edit.newText)))
  ;; the command's stdout is what replaces the document
  (let [command (make-command "tr a-z A-Z")
        {: client : uri} (create-client "(local x 1)"
                                        nil
                                        {:fnlfmt true
                                         :fnlfmt-command command})
        [{: result}] (client:formatting uri)]
    (faith.= "(LOCAL X 1)" (. result 1 :newText)))
  nil)

(fn test-format-disabled []
  (let [{: client : uri} (create-client "(local x 1)" nil {})
        [{: result}] (client:formatting uri)]
    (faith.= json.null result))
  nil)

(fn test-format-failure []
  (let [command (make-command "exit 1")
        {: client : uri} (create-client "(local x 1)"
                                        nil
                                        {:fnlfmt true
                                         :fnlfmt-command command})
        [{: result}] (client:formatting uri)]
    (faith.= json.null result))
  nil)

(fn test-capability []
  (let [command (make-command "cat")
        config (.. "{\"fnlfmt\": true, \"fnlfmt-command\": \"" command "\"}")
        {: initialize-response} (create-client {:main.fnl "(local x 1)"
                                                :.flsproject.json config})
        capabilities (. initialize-response 1 :result :capabilities)]
    (faith.is capabilities.documentFormattingProvider))
  (let [{: initialize-response} (create-client {:main.fnl "(local x 1)"})
        capabilities (. initialize-response 1 :result :capabilities)]
    (faith.= nil capabilities.documentFormattingProvider))
  nil)

{: test-format
 : test-format-disabled
 : test-format-failure
 : test-capability}
