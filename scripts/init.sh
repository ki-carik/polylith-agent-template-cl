#!/usr/bin/env bash
# Fills the template placeholders after copying this folder into a new project,
# and sets the Lisps every brick must build and pass its tests on.
#   scripts/init.sh <project-name> <top-package> [--lisps sbcl,ecl|sbcl|ecl]
#   scripts/init.sh acme-shop acme                 # asks which Lisps (default: both)
#   scripts/init.sh acme-shop com.acme --lisps sbcl
# <project-name>: lowercase, digits and dashes (used for binary, service and AWS names).
# <top-package>: the prefix of every system and package: one or more dot-separated parts of lowercase
#   letters/digits, e.g. acme or com.acme (no dashes). Systems are then named
#   acme.<brick> (components/<brick>/acme.<brick>.asd), packages acme.<brick>.core
#   and acme.<brick>.ifc.
# --lisps: SBCL and ECL (portable code, tested on both), SBCL only, or ECL only.
#   Without it, the script asks when run in a terminal and otherwise keeps both.
#   It sets :lisps in workspace.sexp; change that line later to change the choice.
# Remaining placeholders (e.g. SERVER_PROJECT, DOMAIN) are listed at the end for you to
# fill in by hand or during planning. README.md and this script keep their
# placeholder text: they document the template.
set -euo pipefail
USAGE="usage: $0 <project-name> <top-package> [--lisps sbcl,ecl|sbcl|ecl]"
NAME="${1:?$USAGE}"
NS="${2:?$USAGE}"
LISPS=""
shift 2
while [ $# -gt 0 ]; do
  case "$1" in
    --lisps) LISPS="${2:-}"; shift 2 || { echo "$USAGE" >&2; exit 2; } ;;
    --lisps=*) LISPS="${1#--lisps=}"; shift ;;
    *) echo "$USAGE" >&2; exit 2 ;;
  esac
done
[[ "$NAME" =~ ^[a-z][a-z0-9-]*$ ]] || { echo "project-name must match ^[a-z][a-z0-9-]*$" >&2; exit 2; }
[[ "$NS" =~ ^[a-z][a-z0-9]*(\.[a-z][a-z0-9]*)*$ ]] ||
  { echo "top-package must be dot-separated parts of lowercase letters/digits, e.g. acme or com.acme" >&2; exit 2; }
NS_PATH="${NS//.//}" # com.acme -> com/acme (source folders)

if [ -z "$LISPS" ] && [ -t 0 ]; then
  echo "Which Lisps must every brick build and pass its tests on?"
  echo "  1) SBCL and ECL  (portable code, checked on both; the default)"
  echo "  2) SBCL only     (fast, self-contained binaries)"
  echo "  3) ECL only      (embeddable; binaries need ECL where they run)"
  read -r -p "Choice [1]: " choice
  case "${choice:-1}" in
    1) LISPS=sbcl,ecl ;; 2) LISPS=sbcl ;; 3) LISPS=ecl ;;
    *) echo "Choose 1, 2 or 3." >&2; exit 2 ;;
  esac
fi
case "${LISPS:-sbcl,ecl}" in
  sbcl,ecl|ecl,sbcl) LISPS_SEXP='("sbcl" "ecl")' ;;
  sbcl) LISPS_SEXP='("sbcl")' ;;
  ecl) LISPS_SEXP='("ecl")' ;;
  *) echo "--lisps must be sbcl,ecl, sbcl or ecl" >&2; exit 2 ;;
esac

# Built from pieces so this file never contains (and never rewrites) the placeholders.
O='{{'; C='}}'
P_NAME="${O}PROJECT_NAME${C}"; P_NS="${O}TOP_NS${C}"; P_PATH="${O}TOP_NS_PATH${C}"
# Lisp code spells the top package in lowercase: Quicklisp lowercases system names.
P_NS_LC="${O}top_ns${C}"

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
mapfile -t files < <(grep -rlIF --exclude-dir=.git \
  --exclude-dir=.qlot --exclude=README.md --exclude=init.sh \
  -e "$P_NAME" -e "$P_NS" -e "$P_PATH" -e "$P_NS_LC" . || true)
for f in "${files[@]}"; do
  sed -i -e "s|$P_NAME|$NAME|g" -e "s|$P_PATH|$NS_PATH|g" -e "s|$P_NS|$NS|g" -e "s|$P_NS_LC|$NS|g" "$f"
done
echo "Filled project name=$NAME and top package=$NS in ${#files[@]} files."

# ASDF finds a system by its .asd file name, so file names carry the top package too.
renamed=0
while IFS= read -r -d '' f; do
  mv -- "$f" "$(dirname "$f")/$(basename "$f" | sed "s|$P_NS_LC|$NS|g")"
  renamed=$((renamed + 1))
done < <(find . -path ./.git -prune -o -path ./.qlot -prune -o -type f -name "*$P_NS_LC*" -print0)
echo "Renamed $renamed files."

sed -i -E "s|^([[:space:]]*:lisps[[:space:]]*)\(.*\)|\1$LISPS_SEXP|" workspace.sexp
echo "Lisps: $(scripts/lisps.sh | tr '\n' ' ')(:lisps in workspace.sexp)."
if [ "$LISPS_SEXP" = '("ecl")' ] && [ -d extras/deploy-ec2 ]; then
  echo "Note: extras/deploy-ec2 builds with SBCL; an ECL-only project needs it adapted."
fi

rm -f extras/test.sh # tests the extras of the template itself
# The template's licence is not the project's; one that you put there stays.
if grep -qs '^MIT No Attribution$' LICENSE && grep -qs '^Copyright 2026 Ki Carik$' LICENSE; then
  rm LICENSE
  echo "Removed the template's LICENSE: this project has none until you choose one."
fi

# Where this project came from, so scripts/template-update.sh can bring in later
# template fixes. Recorded from the clone's git, before you replace it with your own.
{
  echo "# The template this project came from; scripts/template-update.sh reads and updates it."
  if git rev-parse --verify -q HEAD >/dev/null 2>&1; then
    echo "source $(git remote get-url origin 2>/dev/null || echo "$ROOT")"
    echo "commit $(git rev-parse HEAD)"
  fi
  echo "project-name $NAME"
  echo "top-package $NS"
} > .template-version
echo "Wrote .template-version (commit it: scripts/template-update.sh reads it)."

[ -f scripts/agents.conf ] || cp scripts/agents.conf.example scripts/agents.conf
echo "Created scripts/agents.conf (gitignored): map tiers to your agent CLIs there."

echo "Placeholders left to fill (by hand or while planning):"
grep -rnoI --exclude-dir=.git --exclude-dir=.qlot --exclude-dir=.github --exclude-dir=.claude --exclude-dir=.agents \
  --exclude=README.md --exclude=init.sh --exclude=prd-template.md -e "${O}[^}]*${C}" . |
  grep -vF '$'"$O" | sort -u || echo "  none"
