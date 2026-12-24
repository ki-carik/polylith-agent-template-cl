#!/usr/bin/env bash
# The app for a person at this computer: http://localhost:8080 until Ctrl-C.
# For a project with a web server; fill in the three values below once it has one.
#
#   scripts/serve.sh               # build when a source is newer, then run
#   PORT=8090 scripts/serve.sh     # on another port
#
# The program gets PORT and what SETTINGS says; its other settings come from the
# environment. Ctrl-C, kill and a closed terminal end it.
set -euo pipefail
cd "$(dirname "$0")/.."

PORT="${PORT:-8080}"

stop() { echo "serve: $*" >&2; exit 1; }

case "$PORT" in *[!0-9]* | ??????*) PORT=0 ;; esac
PORT=$((10#$PORT))               # 08080 is 8080
[ "$PORT" -ge 1 ] && [ "$PORT" -le 65535 ] || stop "PORT must be a number from 1 to 65535."

# --- This project's values: scripts/template-update.sh keeps them. ---
# The folder under projects/ that builds the server, as in extras/deploy-ec2.
SERVER="{{SERVER_PROJECT}}"
# Settings of the program that make sense on this computer only, one NAME=value each, such as
# SECURE=false HOST=localhost "DB_PATH=$PWD/data/main.db" (data/ is gitignored).
SETTINGS=(HOST=localhost)
# What to say besides the address, such as "developer pages: /dev/".
NOTE=""
# ----------------------------------------------------------------------

[ -d "projects/$SERVER" ] || stop "there is no folder projects/$SERVER: write the name of the project that builds the web server into SERVER, at the top of scripts/serve.sh."
BINARY="projects/$SERVER/bin/$SERVER"

# Asked before the build, which would be for nothing.
if (exec 3<>"/dev/tcp/localhost/$PORT") 2>/dev/null; then
  stop "another program uses port $PORT already, perhaps an older start of this one (ss -ltnp shows which). Try PORT=$((PORT < 65535 ? PORT + 1 : 8080)) scripts/serve.sh"
fi

newer_source() {
  [ ! -x "$BINARY" ] ||
    [ -n "$(find workspace.sexp qlfile.lock components bases projects \
      \( -path '*/test' -o -path '*/bin' \) -prune -o -newer "$BINARY" -print -quit)" ]
}

# The build (or the wait for another's) is a program of its own group, so that kill reaches all of it: else
# it would go on without us.
build=""
started=""
end_build() {
  if [ -n "$build" ]; then
    kill -- "-$build" 2>/dev/null || true
    wait "$build" 2>/dev/null || true
  fi
  if [ -n "$started" ]; then
    # A program the ended build was still writing is half a program, and newer
    # than every source: it would be run the next time.
    [ ! "$BINARY" -nt "$started" ] || rm -f "$BINARY"
    rm -f "$started"
  fi
}
trap end_build EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
trap 'exit 129' HUP

# The folder is there before the moment is noted: making it changes the one above it, which would
# be newer than the program and build it once more. One start builds at a time; another waits.
mkdir -p target "$(dirname "$BINARY")"
exec 9> target/serve.lock
if newer_source && ! flock -n 9; then
  echo "Another start builds the program; waiting for it ..."
  setsid flock 9 &
  build=$!
  wait "$build"
  build=""
fi
if newer_source; then
  echo "Building $BINARY (the first build takes a few minutes) ..."
  # A file of the moment the build began: what changes while it runs is newer
  # than the program, and builds it again.
  started="$(mktemp target/serve.XXXXXX)"
  # As scripts/gate.sh --release builds it: with SBCL, or with ECL when that is the only Lisp.
  lisp="$(scripts/lisps.sh | grep -x sbcl || scripts/lisps.sh --default)"
  setsid scripts/lisp.sh "$lisp" "(ws:build \"{{top_ns}}.projects.$SERVER\")" &
  build=$!
  wait "$build" || stop "the build failed; see above."
  build=""
  touch -r "$started" "$BINARY"
  rm -f "$started"
  started=""
fi
exec 9>&-
trap - EXIT INT TERM HUP

echo "Open http://localhost:$PORT${NOTE:+ ($NOTE)}. Ctrl-C ends it."
# exec: the program takes the place of this script, so what ends one ends the other.
exec env "${SETTINGS[@]}" PORT="$PORT" "$BINARY"
