(local faith (require :faith))
(local {: create-client} (require :test.utils))

(fn test-document-color []
  (let [{: client : uri : locations} (create-client "(love.graphics.setColor ==1 0.5 0.2==)")
        expected-range (. locations 1 :range)
        [{: result}] (client:document-color uri)]
    (faith.= 1 (length result))
    (let [info (. result 1)]
      (faith.= expected-range info.range)
      (faith.= 1 info.color.red)
      (faith.= 0.5 info.color.green)
      (faith.= 0.2 info.color.blue)
      (faith.= 1 info.color.alpha)))
  (let [{: client : uri : locations} (create-client "(love.graphics.setBackgroundColor ==0 0.25 1 0.5==)")
        expected-range (. locations 1 :range)
        [{: result}] (client:document-color uri)]
    (faith.= 1 (length result))
    (let [info (. result 1)]
      (faith.= expected-range info.range)
      (faith.= 0.5 info.color.alpha)))
  nil)

(fn test-document-color-ignores-uncolourable-calls []
  ;; only numeric literals can be turned into a color
  (let [{: client : uri} (create-client "(love.graphics.setColor r g b)")
        [{: result}] (client:document-color uri)]
    (faith.= [] result))
  (let [{: client : uri} (create-client "(love.graphics.setColor 1 0.5)")
        [{: result}] (client:document-color uri)]
    (faith.= [] result))
  (let [{: client : uri} (create-client "(print 1 0.5 0.2)")
        [{: result}] (client:document-color uri)]
    (faith.= [] result))
  nil)

(fn test-document-color-with-comments []
  (let [{: client : uri : locations} (create-client "(love.graphics.setColor ==1 ; red\n  0.5 0.2==)")
        expected-range (. locations 1 :range)
        [{: result}] (client:document-color uri)]
    (faith.= 1 (length result))
    (faith.= expected-range (. result 1 :range)))
  nil)

(fn test-color-presentation []
  (let [{: client : uri : locations} (create-client "(love.graphics.setColor ==1 0.5 0.2==)")
        range (. locations 1 :range)
        [{: result}] (client:color-presentation
                               uri
                               range
                               {:red 0 :green 1 :blue 0.25 :alpha 1})
        presentation (. result 1)]
    (faith.= {:label "rgb(0, 1, 0.25)"
              :textEdit {:range range :newText "0 1 0.25"}}
             presentation))
  ;; keep the alpha argument when the original call had one
  (let [{: client : uri : locations} (create-client "(love.graphics.setColor ==0 0 1 0.5==)")
        range (. locations 1 :range)
        [{: result}] (client:color-presentation
                               uri
                               range
                               {:red 0.25 :green 0.5 :blue 1 :alpha 0.75})
        presentation (. result 1)]
    (faith.= "rgba(0.25, 0.5, 1, 0.75)" presentation.label)
    (faith.= "0.25 0.5 1 0.75" (?. presentation :textEdit :newText)))
  nil)

{: test-document-color
 : test-document-color-ignores-uncolourable-calls
 : test-document-color-with-comments
 : test-color-presentation}
