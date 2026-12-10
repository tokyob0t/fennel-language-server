(local faith (require :faith))

;; alas, no io.popen2
(macro with-temp-form [[filename form
                        out cmd] & body]
  `(let [,filename (os.tmpname)]
    (doto (assert (io.open ,filename :w))
      (: :write ,(view form))
      (: :close))
    (let [pipe# (io.popen (.. ,cmd " " ,filename))
          ,out (pipe#:read :*a)]
      ,body
      (os.remove ,filename))
    nil))

(fn test-lint []
  (with-temp-form [f (local x 1)
                   out "./fennel-ls --lint"]
    (faith.= (.. f ":1:7: warning: unused definition: x\n") out)))

(fn test-fix []
  (with-temp-form [f (local x 1)
                   out "./fennel-ls --fix --yes"]
    (faith.= "(local _x 1)" (with-open [file (assert (io.open f))]
                              (file:read :*a)) out))
  (with-temp-form [f [(let [(a b) (values 1 (+ 2))] (+ a b))
                      [(do (print "done doing all the fun things we did!"))]]
                   out "./fennel-ls --fix --yes"]
    (faith.= "[(let [(a b) (values 1 2)] (+ a b))
 [(print \"done doing all the fun things we did!\")]]"
             (with-open [file (assert (io.open f))]
               (file:read :*a)) out)))

(fn run-cli [args]
  (let [pipe (io.popen (.. "./fennel-ls " args " 2>&1; echo \"exit:$?\""))
        output (pipe:read :*a)]
    (pipe:close)
    output))

(fn test-friendly-errors []
  (faith.= (.. "fennel-ls: unknown option: --wat\n"
               "Try 'fennel-ls --help' for more information.\n"
               "exit:1\n")
           (run-cli "--wat"))
  (faith.= (.. "fennel-ls: unexpected argument: file.fnl\n"
               "Try 'fennel-ls --help' for more information.\n"
               "exit:1\n")
           (run-cli "file.fnl"))
  (faith.= (.. "fennel-ls: --config requires a path\n"
               "Try 'fennel-ls --help' for more information.\n"
               "exit:1\n")
           (run-cli "--config"))
  (faith.= (.. "fennel-ls: --lint requires at least one file\n"
               "Try 'fennel-ls --help' for more information.\n"
               "exit:1\n")
           (run-cli "--lint"))
  (faith.= (.. "fennel-ls: --fix requires at least one file\n"
               "Try 'fennel-ls --help' for more information.\n"
               "exit:1\n")
           (run-cli "--fix"))
  ;; a missing file is reported with its path, not a traceback
  (let [path (os.tmpname)
        _ (os.remove path)
        output (run-cli (.. "--lint " path))]
    (faith.is (output:find (.. "fennel-ls: could not read file: " path) 1 true))
    (faith.is (output:find "exit:1" 1 true)))
  nil)

{: test-lint
 : test-fix
 : test-friendly-errors}
