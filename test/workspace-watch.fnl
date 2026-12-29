(local faith (require :faith))
(local {: view} (require :fennel))
(local {: create-client} (require :test.utils))

(fn watcher-patterns [message]
  (let [registration (. message.params.registrations 1)]
    (icollect [_ watcher (ipairs registration.registerOptions.watchers)]
      watcher.globPattern)))

(fn has-pattern? [patterns expected]
  (accumulate [found false _ pattern (ipairs patterns) &until found]
    (= pattern expected)))

(fn test-register-watchers []
  (let [{: client} (create-client {:main.fnl ""}
                                  {:capabilities
                                   {:general {:positionEncodings [:utf-8]}
                                    :workspace {:didChangeWatchedFiles
                                                {:dynamicRegistration true}}}})
        [message] (client:initialized)]
    (faith.= "client/registerCapability" message.method (view message))
    (faith.= "workspace/didChangeWatchedFiles"
             (. message.params.registrations 1 :method))
    (let [patterns (watcher-patterns message)]
      (faith.is (has-pattern? patterns "**/*.fnl") (view patterns))
      (faith.is (has-pattern? patterns "**/*.fnlm") (view patterns))
      (faith.is (has-pattern? patterns "**/*.lua") (view patterns))
      (faith.is (has-pattern? patterns "**/.flsproject.json") (view patterns))))
  nil)

(fn test-no-registration-without-capability []
  (let [{: client} (create-client {:main.fnl ""})
        messages (client:initialized)]
    (faith.= 0 (length messages)))
  nil)

{: test-register-watchers
 : test-no-registration-without-capability}
