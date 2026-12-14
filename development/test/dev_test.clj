(ns dev-test
  (:require [clojure.test :refer [deftest is testing use-fixtures]]
            [dev]))

(use-fixtures :each (fn [t] (dev/stop!) (t) (dev/stop!)))

(defn- recording-parts [log & {:keys [fail]}]
  (vec (for [k [:a :b :c]]
         [k
          (fn [config]
            (when (= k fail) (throw (ex-info "boom" {})))
            (swap! log conj [:start k])
            {:part k :port (:port config)})
          (fn [v] (swap! log conj [:stop (:part v)]))])))

(deftest start-stop-lifecycle-test
  (let [log (atom [])]
    (testing "starts parts in order with the merged config"
      (is (= {:running? true :parts [:a :b :c] :config {:port 1234}}
             (dev/start! {:port 1234 :parts (recording-parts log)})))
      (is (= {:part :b :port 1234} (dev/running :b))))
    (testing "start! is idempotent while running"
      (dev/start! {:parts (recording-parts log)})
      (is (= 3 (count @log))))
    (testing "stops in reverse order and is safe to repeat"
      (is (= {:running? false :parts [] :config nil} (dev/stop!)))
      (dev/stop!)
      (is (= [[:start :a] [:start :b] [:start :c] [:stop :c] [:stop :b] [:stop :a]]
             @log)))))

(deftest failed-start-rolls-back-test
  (let [log (atom [])]
    (is (thrown-with-msg? clojure.lang.ExceptionInfo #":c failed to start"
                          (dev/start! {:parts (recording-parts log :fail :c)})))
    (is (= [[:start :a] [:start :b] [:stop :b] [:stop :a]] @log))
    (is (false? (:running? (dev/status))))))

(deftest default-config-test
  (is (pos-int? (:port (dev/default-config)))))
