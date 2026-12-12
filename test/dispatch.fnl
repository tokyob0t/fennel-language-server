(local faith (require :faith))
(local dkjson (require :dkjson))
(local dispatch (require :fennel-ls.dispatch))

(fn handle [msg]
  "Run `msg` through the dispatcher and return everything it sent."
  (let [out []]
    (dispatch.handle {:queue {}} (fn [response] (table.insert out response)) msg)
    out))

(fn test-null-response []
  ;; Neovim answers `client/registerCapability` with `result: null`, and dkjson
  ;; decodes that `null` as `nil`.
  (faith.= [] (handle (dkjson.decode "{\"jsonrpc\":\"2.0\",\"id\":1,\"result\":null}")))
  (faith.= [] (handle {:jsonrpc "2.0" :id 2}))
  nil)

(fn test-response-with-result []
  (faith.= [] (handle {:jsonrpc "2.0" :id 3 :result {}}))
  nil)

(fn test-error-response []
  ;; A client rejecting an optional request must not crash the server.
  (faith.= [] (handle {:jsonrpc "2.0" :id 3
                       :error {:code -32601 :message "nope"}}))
  nil)

(fn test-malformed-message []
  (let [out (handle {:id 7})]
    (faith.= 1 (length out))
    (faith.= -32600 (. out 1 :error :code))
    (faith.= "invalid message" (. out 1 :error :message))
    (faith.= 7 (. out 1 :id)))
  nil)

(fn test-parse-error []
  (let [out (handle "broken json")]
    (faith.= 1 (length out))
    (faith.= -32700 (. out 1 :error :code))
    (faith.= "broken json" (. out 1 :error :message)))
  nil)

{: test-null-response
 : test-response-with-result
 : test-error-response
 : test-malformed-message
 : test-parse-error}
