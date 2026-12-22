(require :fennel)
(local dispatch (require :fennel-ls.dispatch))
(local json-rpc (require :fennel-ls.json-rpc))
(local lint (require :fennel-ls.lint))
(local utils (require :fennel-ls.utils))
(local files (require :fennel-ls.files))
(local config (require :fennel-ls.config))
(local {: severity->string &as message} (require :fennel-ls.message))

(fn print-diagnostic [filename {:message msg : range : severity}]
  (print (: "%s:%s:%s: %s: %s" :format
            filename
            ;; LSP line numbers are zero-indexed, but Emacs and Vim both use
            ;; 1-indexing for this.
            (if (= range message.unknown-range) "?" (+ range.start.line 1))
            (if (= range message.unknown-range) "?" range.start.character)
            (or (. severity->string severity) "?")
            msg)))

(fn usage-error [msg]
  (io.stderr:write "fennel-ls: " msg "\n")
  (io.stderr:write "Try 'fennel-ls --help' for more information.\n")
  (os.exit 1))

(fn get-file [server uri filename]
  (let [(ok result) (pcall files.get-by-uri server uri)]
    (if (not ok)
        (usage-error (tostring result))
        (if result
            result
            (usage-error (.. "could not read file: " filename))))))

(fn initialize [server]
  (let [params {:capabilities {:general {:positionEncodings [:utf-8]}}
                :clientInfo {:name "fennel-ls"}
                :rootUri "file://."}]
    (config.initialize server params)
    (each [_ {:params {: message}} (ipairs server.queue)]
      (print "WARN:" message))))

(λ lint-files [server filenames]
  "non-interactive mode that gets executed from CLI with --lint.
   runs lints on each file, then formats and prints them"
  (initialize server)
  (var should-err? false)
  (each [_ filename (ipairs filenames)]
    (let [uri (case filename
                "-" :stdin
                _ (.. "file://" filename))
          file (get-file server uri filename)]
      (lint.add-lint-diagnostics server file)
      (each [_ diagnostic (ipairs file.diagnostics)]
        (set should-err? true)
        (print-diagnostic filename diagnostic))))
  (when should-err?
    (os.exit 1)))

(λ apply-changes [server filename changes]
  (let [input (io.open filename "r")]
    (if (not input)
        (usage-error (.. "could not read file: " filename))
        (let [contents (input:read :*a)
              _ (input:close)
              new (utils.apply-edits contents changes server.position-encoding)
              output (io.open filename "w")]
          (if (not output)
              (usage-error (.. "could not write file: " filename))
              (do
                (output:write new)
                (output:close)))))))

(λ confirm [msg]
  (io.write msg)
  (case (io.read) (where (or "" "y" "Y" "yes")) true))

(λ fix-files [server filenames --yes]
  (initialize server)
  (each [_ filename (ipairs filenames)]
    (let [uri (case filename
                "-" :stdin
                _ (.. "file://" filename))
          file (get-file server uri filename)]
      (lint.add-lint-diagnostics server file)
      (case [(next file.diagnostics)]
        [_ {: fix &as diagnostic}]
        (let [{: title : changes} (fix)
              query (: "Apply fix? [Y/n] %s " :format title)]
          (print-diagnostic filename diagnostic)
          (when (or --yes (confirm query))
            (apply-changes server filename changes)
            (fix-files server [filename] --yes)))))))

(λ main-loop [server in out]
  (local send (partial json-rpc.write out))
  (while true
    (let [msg (json-rpc.read in)]
      (dispatch.handle server send msg)
      (while (next server.files-pending-lint)
        (let [msg (json-rpc.try-read in)]
          (if msg
              (dispatch.handle server send msg)
              (let [uri (next server.files-pending-lint)
                    file (files.get-by-uri server uri)]
                (lint.add-lint-diagnostics server file)
                (send (message.diagnostics file))
                (tset server.files-pending-lint uri nil))))))))

(λ handle-one-message [server msg]
  "handles a message, and returns all the responses in a table.
   used for tests"
  (let [out []]
    (dispatch.handle server (partial table.insert out) msg)
    (each [uri (pairs server.files-pending-lint)]
      (let [file (files.get-by-uri server uri)]
        (lint.add-lint-diagnostics server file)
        (table.insert out (message.diagnostics file))
        (tset server.files-pending-lint uri nil)))
    out))

(local {: version} (require :fennel-ls.utils))
(local help "Usage: fennel-ls [FLAG] [FILES]

Run fennel-ls, the Fennel language server and linter.

  --lint FILES     : Run the linter on the provided files
                     a single dash (-) can be used to read from stdin
  --fix [-y] FILES : Run suggested fixes from linters on files
  --server         : Start the language server (stdio mode only)
                     optional, this is the default with no arguments

  --config PATH    : Read JSON configuration from alternate file
  --help           : Display this text
  --version        : Show version")

(λ parse-args [args]
  "Separate `--config PATH` from the remaining arguments. Returns the server,
   the remaining arguments, and an error message when the flag has no value."
  (let [server {}
        remaining []]
    (var i 1)
    (var error-message nil)
    (while (and (<= i (length args)) (not error-message))
      (let [arg (. args i)]
        (if (= arg :--config)
            (let [value (. args (+ i 1))]
              (if (and (= :string (type value))
                       (not= "-" (value:sub 1 1)))
                  (do
                    (set server.config-path value)
                    (set i (+ i 2)))
                  (set error-message "--config requires a path")))
            (do
              (table.insert remaining arg)
              (set i (+ i 1))))))
    (values server remaining error-message)))

(λ main [arg]
  (let [(server args config-error) (parse-args arg)]
    (if config-error
        (usage-error config-error)
        (if (not (next args))
            (main-loop server (io.input) (io.output))
            (case args
              (where (or ["-h"] ["--help"])) (print help)
              (where (or ["-v"] ["--version"])) (print version)
              (where (or ["-l" & filenames] ["--lint" & filenames]))
              (if (next filenames)
                  (lint-files server filenames)
                  (usage-error "--lint requires at least one file"))
              ["--server"] (main-loop server (io.input) (io.output))
              ["--fix" "-y" & filenames]
              (if (next filenames)
                  (fix-files server filenames true)
                  (usage-error "--fix requires at least one file"))
              ["--fix" "--yes" & filenames]
              (if (next filenames)
                  (fix-files server filenames true)
                  (usage-error "--fix requires at least one file"))
              ["--fix" & filenames]
              (if (next filenames)
                  (fix-files server filenames false)
                  (usage-error "--fix requires at least one file"))
              _ (let [unknown (. args 1)]
                  (usage-error (if (= "-" (unknown:sub 1 1))
                                   (.. "unknown option: " unknown)
                                   (.. "unexpected argument: " unknown)))))))))

{: main
 : handle-one-message}
