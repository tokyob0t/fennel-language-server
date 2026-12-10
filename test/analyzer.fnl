(local faith (require :faith))
(local analyzer (require :fennel-ls.analyzer))
(local files (require :fennel-ls.files))
(local utils (require :fennel-ls.utils))
(local {: create-client} (require :test.utils))

(fn search-at [server uri position]
  (let [file (files.get-by-uri server uri)
        byte (utils.position->byte file.text position server.position-encoding)
        (symbol _parents) (analyzer.find-symbol server file byte)]
    (analyzer.search server file symbol {} {:byte byte})))

(fn test-search-cache []
  (let [{: client : uri : cursor} (create-client "(local x 1)\n|x")
        server client.server
        first (search-at server uri cursor)
        second (search-at server uri cursor)]
    (faith.= 1 first.definition)
    ;; a repeated search is served from the cache
    (faith.is (rawequal first second))
    ;; recompiling the file drops the cache
    (client:change-text! uri [{:text "(local x 2)\nx"}])
    (let [third (search-at server uri {:line 1 :character 1})]
      (faith.= 2 third.definition)
      (faith.is (not (rawequal second third)))))
  nil)

{: test-search-cache}
