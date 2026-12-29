"Searcher
This module is responsible for resolving (require) calls. It has all the logic
for using the name of a module and find the corresponding URI.
I suspect this file may be gone after a bit of refactoring."

(local {: absolute-path?
        : path-sep
        : path-join} (require :fennel-ls.utils))
(local {: uri->path
        : path->uri} (require :fennel-ls.uri))
(λ add-workspaces-to-path [path ?workspaces]
  "Make every relative path be relative to every workspace."
  (let [result []]
    (each [path (path:gmatch "[^;]+")]
      (if (absolute-path? path)
          (table.insert result path)
          (icollect [_ workspace (ipairs (or ?workspaces [])) &into result]
            (path-join (uri->path workspace) path))))
    (table.concat result ";")))

(fn file-exists? [server uri]
  (or (?. server.preload uri)
      (case (io.open (uri->path uri))
        f (do (f:close) true))))

(fn lookup-in-path [server root-path mod path]
  (accumulate [uri nil
               segment (: (or path "") :gmatch "[^;]+")
               &until uri]
    (let [segment (segment:gsub "%?" mod)
          segment (if (absolute-path? segment)
                    segment
                    (path-join root-path segment))
          segment (path->uri segment)]
      (if (file-exists? server segment)
        segment))))

(λ lookup [{:configuration {: fennel-path : macro-path : package-path}
            :root-uri ?root-uri
            &as server} mod macro?]
  "Use the configured paths to find a file on disk"
  (when ?root-uri
    (let [mod (mod:gsub "%." path-sep)
          root-path (uri->path ?root-uri)]
      (or (lookup-in-path server root-path mod (if macro? macro-path fennel-path))
          (when (not macro?)
            (lookup-in-path server root-path mod package-path))))))

{: lookup
 : add-workspaces-to-path}
