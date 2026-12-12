(local faith (require :faith))
(local {: view} (require :fennel))
(local {: create-client} (require :test.utils))

(fn report-for [items uri]
  (accumulate [found nil _ report (ipairs items) &until found]
    (when (= uri (. report :uri))
      report)))

(fn test-workspace-diagnostic []
  (let [{: client : uri} (create-client
                           {:foo.fnl "(local unused 1)"
                            :main.fnl "(local used 1)\n(print used)"})
        [{: result}] (client:workspace-diagnostic)
        foo-uri (.. (string.gsub uri "main%.fnl$" "") "foo.fnl")
        foo-report (report-for result.items foo-uri)
        main-report (report-for result.items uri)]
    (faith.= "full" foo-report.kind)
    (faith.is (< 0 (length foo-report.items))
              (.. "expected diagnostics for foo.fnl:\n" (view result)))
    (faith.= "unused-definition" (. foo-report.items 1 :code))
    (faith.= "full" main-report.kind)
    (faith.= 0 (length main-report.items)))
  nil)

(fn test-workspace-diagnostic-invalidates []
  (let [{: client : uri} (create-client
                           {:foo.fnl "(local unused 1)"
                            :main.fnl "(local used 1)\n(print used)"})
        [{: result}] (client:workspace-diagnostic)
        foo-uri (.. (string.gsub uri "main%.fnl$" "") "foo.fnl")]
    (faith.= 1 (length (. (report-for result.items foo-uri) :items)))
    (client:change-text! foo-uri [{:text "(local used 1)\n(print used)"}])
    (let [[{: result}] (client:workspace-diagnostic)]
      (faith.= 0 (length (. (report-for result.items foo-uri) :items))
               (view result))))
  nil)

{: test-workspace-diagnostic
 : test-workspace-diagnostic-invalidates}
