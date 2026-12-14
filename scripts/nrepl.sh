#!/usr/bin/env bash
# Start, find and stop THIS workspace's nREPL without touching other projects' REPLs.
#
#   scripts/nrepl.sh start     # start in the background (no-op if running); prints the port
#   scripts/nrepl.sh port      # prints the port (exit 1 if not running)
#   scripts/nrepl.sh stop      # stops the nREPL this script started
#   scripts/nrepl.sh restart   # after a deps.edn change (Classpath Refresh Rule)
#
#   NREPL_PORT=$(scripts/nrepl.sh start)
#   clj-nrepl-eval -p "$NREPL_PORT" '(+ 1 2)'
#
# Aliases: NREPL_ALIASES (default :dev:test, plus :+default when deps.edn has
# profiles). The port is chosen by nREPL (never hardcoded) and read from
# .nrepl-port; the PID is kept in .nrepl-pid (both gitignored).
set -euo pipefail
cd "$(dirname "$0")/.."

PID_FILE=.nrepl-pid
PORT_FILE=.nrepl-port
LOG=target/nrepl.log

running() { [ -f "$PID_FILE" ] && kill -0 "$(cat "$PID_FILE")" 2>/dev/null; }

aliases() {
  if [ -n "${NREPL_ALIASES:-}" ]; then echo "$NREPL_ALIASES"
  elif grep -q ':+default' deps.edn; then echo ":dev:test:+default"
  else echo ":dev:test"; fi
}

start() {
  if running && [ -f "$PORT_FILE" ]; then cat "$PORT_FILE"; return; fi
  rm -f "$PORT_FILE" "$PID_FILE"
  mkdir -p target
  # setsid: own process group, so stop can take down the clojure wrapper and the JVM together.
  setsid clojure -M"$(aliases)":nrepl >"$LOG" 2>&1 < /dev/null &
  echo $! > "$PID_FILE"
  for _ in $(seq 240); do # first start may download dependencies
    [ -s "$PORT_FILE" ] && { cat "$PORT_FILE"; return; }
    running || { echo "nREPL exited; see $LOG" >&2; tail -20 "$LOG" >&2; exit 1; }
    sleep 0.5
  done
  echo "nREPL did not write $PORT_FILE within 120s; see $LOG" >&2
  exit 1
}

stop() {
  if running; then
    pid="$(cat "$PID_FILE")"
    kill -- "-$pid" 2>/dev/null || kill "$pid" 2>/dev/null || true
    for _ in $(seq 20); do kill -0 "$pid" 2>/dev/null || break; sleep 0.25; done
    kill -0 "$pid" 2>/dev/null && kill -9 -- "-$pid" 2>/dev/null || true
  fi
  rm -f "$PID_FILE" "$PORT_FILE"
  echo "stopped"
}

case "${1:-}" in
  start) start ;;
  port) if running && [ -s "$PORT_FILE" ]; then cat "$PORT_FILE"; else exit 1; fi ;;
  stop) stop ;;
  restart) stop >/dev/null; start ;;
  *) sed -n '2,13p' "$0"; exit 2 ;;
esac
