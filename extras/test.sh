#!/usr/bin/env bash
# For the template itself: adds every optional component to a new project, as its README says, and
# runs its tests; then builds the web server and asks it for a page. scripts/gate.sh sees only what is in components/, bases/ and projects/, so run
# this after a change in extras/. scripts/init.sh removes it from projects.
#
#   extras/test.sh [--keep] [sbcl|ecl ...]    # both Lisps by default; --keep leaves the project
set -euo pipefail
cd "$(dirname "$0")/.."
KEEP=""
[ "${1:-}" != --keep ] || { KEEP=1; shift; }
[ $# -gt 0 ] || set -- sbcl ecl

P="$(mktemp -d "${TMPDIR:-/tmp}/extras-test.XXXXXX")"
trap '[ -n "$KEEP" ] && echo "The project: $P" || rm -rf "$P"' EXIT
{ git ls-files; git ls-files -o --exclude-standard; } | sort -u | tar -cf - -T - | tar -xf - -C "$P"
[ ! -d .qlot ] || cp -r .qlot "$P/"
cd "$P"
git init -q .
scripts/init.sh demo acme --lisps sbcl,ecl > init.log
[ ! -e LICENSE ] || { echo "FAIL init.sh left the licence of the template in the project"; exit 1; }

# The commands of each README, so that they are tested too.
for extra in fetch settings storage web; do
  awk '/^```bash/ {on=1; next} /^```/ {on=0} on' "extras/$extra/README.md" > "add-$extra.sh"
  bash -euo pipefail "add-$extra.sh" > "add-$extra.log" 2>&1 || { tail -20 "add-$extra.log"; exit 1; }
done
sed -i 's/"acme.hello-cli")/"acme.hello-cli" "acme.fetch" "acme.settings" "acme.db" "acme.notes-fake" "acme.web")/' development/acme.development.asd
sed -i 's/("acme.web")/("acme.web" "acme.notes-live")/' projects/server/acme.projects.server.asd
sed -i 's/:projects ("hello-cli")/:projects ("hello-cli" "server")/' workspace.sexp

scripts/poly check
pids=()
for lisp in "$@"; do
  (code=0; for brick in fetch settings db notes notes-fake notes-live web; do scripts/check.sh "acme.$brick" --lisp "$lisp" || code=1; done; exit $code) &
  pids+=($!)
done
code=0
for pid in "${pids[@]}"; do wait "$pid" || code=1; done

# The program itself: a library may be there in tests and missing in the built program.
port=18470
for lisp in "$@"; do
  port=$((port + 1))
  scripts/lisp.sh "$lisp" '(ws:build "acme.projects.server")' > "build-$lisp.log" 2>&1 || true
  # A wrong setting: it must say so and end, not serve.
  if refusal="$(PORT=99999 timeout 10 projects/server/bin/server 2>&1)" ||
      ! grep -q "PORT must be a number" <<< "$refusal"; then
    echo "FAIL server program ($lisp), wrong setting: ${refusal:0:300}"; code=1
  fi
  PORT=$port projects/server/bin/server > "server-$lisp.log" 2>&1 &
  server=$!
  for _ in $(seq 40); do
    answer="$(curl -s "http://localhost:$port/health" || true)"
    [ -z "$answer" ] || break
    sleep 0.25
  done
  if [ "$answer" = ok ]; then echo "ok server program ($lisp)"
  else echo "FAIL server program ($lisp): $(head -c 300 "server-$lisp.log")"; code=1; fi
  kill "$server" 2>/dev/null || true
  if ! wait "$server" 2>/dev/null || [ "$(tail -1 "server-$lisp.log")" != "Stopped." ]; then
    echo "FAIL server program ($lisp): not stopped in good order by kill"; code=1
  fi
  rm -rf projects/server/bin
done
exit $code
