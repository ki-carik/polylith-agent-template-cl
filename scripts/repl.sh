#!/usr/bin/env bash
# A Swank server with the whole development system loaded, for people working
# from an editor (SLIME, SLY, Lem...). Agents do not need it: they use check.sh.
#
#   scripts/repl.sh start     # start in the background (no-op if running); prints the port
#   scripts/repl.sh port      # prints the port (exit 1 if not running)
#   scripts/repl.sh stop      # stops the server this script started
#   scripts/repl.sh restart   # after a qlfile or .asd change
#
# The port is picked by the OS (never hardcoded), bound to 127.0.0.1 and written
# to .swank-port; the PID is kept in .swank-pid (both gitignored). Connect with
# M-x slime-connect RET 127.0.0.1 RET <port>. It runs on the first Lisp in :lisps
# (workspace.sexp); REPL_LISP=ecl scripts/repl.sh start picks another.
set -euo pipefail
cd "$(dirname "$0")/.."

PID_FILE=.swank-pid
PORT_FILE=.swank-port
LOG=target/repl.log

running() { [ -f "$PID_FILE" ] && kill -0 "$(cat "$PID_FILE")" 2>/dev/null; }

start() {
  if running && [ -s "$PORT_FILE" ]; then cat "$PORT_FILE"; return; fi
  rm -f "$PORT_FILE" "$PID_FILE"
  mkdir -p target
  # setsid: its own process group, so stop takes down exactly this server.
  setsid scripts/lisp.sh "${REPL_LISP:-$(scripts/lisps.sh --default)}" "(ws:serve-swank \"$PORT_FILE\")" >"$LOG" 2>&1 </dev/null &
  echo $! > "$PID_FILE"
  for _ in $(seq 600); do # the first start may compile libraries
    [ -s "$PORT_FILE" ] && { cat "$PORT_FILE"; return; }
    running || { echo "Swank exited; see $LOG" >&2; tail -20 "$LOG" >&2; exit 1; }
    sleep 0.5
  done
  echo "Swank did not write $PORT_FILE within 300s; see $LOG" >&2
  exit 1
}

stop() {
  if running; then
    pid="$(cat "$PID_FILE")"
    kill -- "-$pid" 2>/dev/null || kill "$pid" 2>/dev/null || true
    for _ in $(seq 20); do kill -0 "$pid" 2>/dev/null || break; sleep 0.25; done
    if kill -0 "$pid" 2>/dev/null; then kill -9 -- "-$pid" 2>/dev/null || true; fi
  fi
  rm -f "$PID_FILE" "$PORT_FILE"
  echo "stopped"
}

case "${1:-}" in
  start) start ;;
  port) if running && [ -s "$PORT_FILE" ]; then cat "$PORT_FILE"; else exit 1; fi ;;
  stop) stop ;;
  restart) stop >/dev/null; start ;;
  *) sed -n '2,12p' "$0"; exit 2 ;;
esac
