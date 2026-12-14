(ns build
  "Packages a Polylith project into one runnable jar:
  `clojure -T:build uber` (projects/server) or `clojure -T:build uber :project '\"worker\"'`.
  Output: target/<project>/{{PROJECT_NAME}}.jar. Build any ClojureScript release
  bundle first (`npx shadow-cljs release app`) when the jar serves it.
  Run it with `java -jar target/server/{{PROJECT_NAME}}.jar -m <main-ns>` (no AOT:
  clojure.main loads the sources, so no :gen-class is needed)."
  (:require [clojure.tools.build.api :as b]))

(def ^:private dev-only-assets
  "Dev-build leftovers that must never ship (shadow-cljs dev output)."
  ["public/js/cljs-runtime/.*" "public/js/manifest\\.edn"])

(defn uber
  "Builds the uberjar for `:project` (default \"server\")."
  [{:keys [project] :or {project "server"}}]
  (let [project (str project)
        out-dir (str "target/" project)
        uber-file (str out-dir "/{{PROJECT_NAME}}.jar")]
    (b/delete {:path out-dir})
    (b/uber {:class-dir (str out-dir "/classes")
             :uber-file uber-file
             ;; :local/root paths in projects/<p>/deps.edn are relative to that dir.
             :basis (b/with-project-root (str "projects/" project)
                      (b/create-basis {:project "deps.edn"}))
             :main 'clojure.main
             :exclude dev-only-assets})
    (println "Built" uber-file)))
