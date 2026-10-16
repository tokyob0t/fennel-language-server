"Docs

Handles grabbing the documentation from sources other than fennel code;
* Lua Standard Library (generated from the lua manuals)
* Fennel's special forms and macros (taken from internal `fennel.compiler` API)
* external user docsets (from the user's filesystem)"

(local {: path-join} (require :fennel-ls.utils))
(local fennel (require :fennel))
(local {:metadata METADATA
        :scopes {:global {:specials SPECIALS
                          :macros MACROS}
                 :compiler compiler-scope}}
  (require :fennel.compiler))

(local docset-ext ".lua")
(local data-dir (path-join (or (os.getenv "XDG_DATA_HOME")
                             (path-join (or (os.getenv "HOME") "") ".local/share"))
                  "fennel-ls/docsets/"))

(local specials
  (collect [name value (pairs SPECIALS)]
    name {:binding name :metadata (. METADATA value)}))

(local macros*
  (collect [name value (pairs MACROS)]
    name {:binding name :metadata (. METADATA value)}))

(local lua-versions
       {:lua5.1 (require :fennel-ls.docs.generated.lua51)
        :lua5.2 (require :fennel-ls.docs.generated.lua52)
        :lua5.3 (require :fennel-ls.docs.generated.lua53)
        :lua5.4 (require :fennel-ls.docs.generated.lua54)
        :lua5.5 (require :fennel-ls.docs.generated.lua55)
        :union {}})

;; aliases
(set lua-versions.lua51 (. lua-versions "lua5.1"))
(set lua-versions.lua52 (. lua-versions "lua5.2"))
(set lua-versions.lua53 (. lua-versions "lua5.3"))
(set lua-versions.lua54 (. lua-versions "lua5.4"))
(set lua-versions.lua55 (. lua-versions "lua5.5"))

(fn get-lua-version [version]
  (or (. lua-versions version) lua-versions.lua55))

;; work around a mistake in Lua's own manual
(set lua-versions.lua51.package.fields.config
     lua-versions.lua52.package.fields.config)

;; deprecated but not removed
(each [_ f (ipairs [:atan2 :cosh :sinh :tanh :pow :frexp :ldexp])]
  (set (. lua-versions.lua53.math.fields f) (. lua-versions.lua52.math.fields f)))

(set lua-versions.lua53.bit32 lua-versions.lua52.bit32)

(each [_ version (pairs lua-versions)]
  (each [k v (pairs version)]
    (set (. lua-versions.union k) v)))

(set lua-versions.intersection
     (collect [k v (pairs lua-versions.lua51)]
       (if (. lua-versions.lua55 k) (values k v))))

(local libraries {})

(λ load-library [name]
  (let [path (.. data-dir name docset-ext)]
    (case (io.open path)
      f (let [docs (fennel.load-code (f:read :*all) {})]
          (f:close)
          (docs))
      _ {:status :not-found
         :msg (string.format "Could not find docset for library %s at %s\nSee %s"
                             name path
                             "https://dev.fennel-lang.org/wiki/LanguageServer")})))

(λ get-library [name]
   (when (not (. libraries name))
     (let [docs (load-library name)]
       (tset libraries name docs)))
   (. libraries name))

(fn get-all-globals [server]
  (let [result []]
    (each [library enabled? (pairs server.configuration.libraries)]
      (when enabled?
        (icollect [name (pairs (get-library library)) &into result]
          name)))
    (icollect [name (pairs (get-lua-version server.configuration.lua-version))
               &into result]
      name)))

(fn get-library-global [server global-name]
  (accumulate [g nil library-name enabled? (pairs server.configuration.libraries)
               &until g]
    (and enabled? (. (get-library library-name) global-name))))

(fn get-global [server ?scope global-name]
  (or (get-library-global server global-name)
      (. (get-lua-version server.configuration.lua-version) global-name)
      (if (do (var x ?scope)
             (while (and x (not= x compiler-scope))
               (set x x.parent))
             (= x compiler-scope))
        (. (require :fennel-ls.docs.generated.compiler-env) global-name))))

(local literals
  {:nil {:definition (fennel.sym :nil)
         :metadata {:fnl/docstring "Represents the absence of a useful value."
                    :fls/itemKind "Keyword"}}
   :true {:definition true
          :metadata {:fnl/docstring "A boolean value representing truth."
                     :fls/itemKind "Keyword"}}
   :false {:definition false
           :metadata {:fnl/docstring "A boolean value representing falsehood."
                      :fls/itemKind "Keyword"}}
   :.nan {:definition .nan
          :metadata {:fnl/docstring "NaN"
                     :fls/itemKind "Constant"}}
   :.inf {:definition .inf
          :metadata {:fnl/docstring "inf"
                     :fls/itemKind "Constant"}}})

(fn get-builtin [_server builtin-name]
  (or (. specials builtin-name)
      (. macros* builtin-name)
      (. literals builtin-name)))

(λ validate-lua-version [lua-version invalid]
  (case (. lua-versions lua-version)
   version_ lua-version
   _ (invalid (.. "fennel-ls doesn't know about lua version "
                  lua-version
                  "\nThe known versions are: "
                  (fennel.view (doto (icollect [k (pairs lua-versions)] k)
                                     table.sort))))))

(λ validate-libraries [libraries invalid]
  (collect [library-name (pairs libraries)]
    (case (get-library library-name)
      {:status :not-found : msg} (invalid msg)
      _ (values library-name true))))

{: get-global
 : get-builtin
 : get-all-globals
 : validate-lua-version
 : validate-libraries
 : literals}
