(ns dev
  "REPL lifecycle for the development project: (start!), (stop!), (restart!), (status).

  The system is an ordered vector of parts, each [key start-fn stop-fn]:
  `start-fn` takes the config map and returns the running value (a server, a
  store, a scheduler); `stop-fn` takes that value. Parts start in order and
  stop in reverse; if one fails to start, the ones already started are stopped
  and the error is rethrown, so the REPL never holds a half-started system.

  Wire bases here as they are built, e.g.
    [:http #(api-server/start! %) api-server/stop!]
  by adding them to `parts` (and their `:require`).")

(defonce ^:private system (atom nil))

(def parts
  "The parts `start!` uses when the config has no :parts. Empty until a base exists."
  [])

(defn default-config
  "Config `start!` merges the caller's options over."
  []
  {:port (or (some-> (System/getenv "PORT") parse-long) 3000)})

(defn- stop-parts! [started]
  (doseq [[_ stop-fn value] (reverse started)]
    (try (stop-fn value)
         (catch Exception e
           (println "dev: stop failed:" (ex-message e))))))

(defn- start-parts [config ps]
  (loop [[[k start-fn stop-fn] & more :as todo] ps
         started []]
    (if (empty? todo)
      started
      (let [value (try (start-fn config)
                       (catch Exception e
                         (stop-parts! started)
                         (throw (ex-info (str "dev: " k " failed to start")
                                         {:part k} e))))]
        (recur more (conj started [k stop-fn value]))))))

(defn status
  "{:running? bool :parts [keys] :config map-or-nil}"
  []
  (if-let [{:keys [started config]} @system]
    {:running? true :parts (mapv first started) :config config}
    {:running? false :parts [] :config nil}))

(defn running
  "The running value of part `k` (e.g. the server), or nil."
  [k]
  (some (fn [[pk _ v]] (when (= pk k) v)) (:started @system)))

(defn start!
  "Starts the system unless it is running. `opts` are merged over
  `default-config`; `:parts` overrides `parts` (handy in tests)."
  ([] (start! {}))
  ([opts]
   (when-not @system
     (let [config (merge (default-config) (dissoc opts :parts))
           started (start-parts config (or (:parts opts) parts))]
       (reset! system {:started started :config config})))
   (status)))

(defn stop!
  "Stops every running part in reverse order. Safe to call when stopped."
  []
  (when-let [{:keys [started]} @system]
    (stop-parts! started)
    (reset! system nil))
  (status))

(defn restart!
  "stop! then start! with the same options."
  ([] (restart! {}))
  ([opts] (stop!) (start! opts)))
