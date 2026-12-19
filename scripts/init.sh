#!/usr/bin/env bash
# Fills the template placeholders after copying this folder into a new project.
#   scripts/init.sh <project-name> <top-package>
#   scripts/init.sh acme-shop acme
#   scripts/init.sh acme-shop com.acme
# <project-name>: lowercase, digits and dashes (used for binary, service and AWS names).
# <top-package>: the prefix of every system and package: one or more dot-separated parts of lowercase
#   letters/digits, e.g. acme or com.acme (no dashes). Systems are then named
#   acme.<brick> (components/<brick>/acme.<brick>.asd), packages acme.<brick>.core
#   and acme.<brick>.ifc.
# Remaining placeholders (e.g. SERVER_PROJECT, DOMAIN) are listed at the end for you to
# fill in by hand or during planning. README.md and this script keep their
# placeholder text: they document the template.
set -euo pipefail
NAME="${1:?usage: $0 <project-name> <top-package>}"
NS="${2:?usage: $0 <project-name> <top-package>}"
[[ "$NAME" =~ ^[a-z][a-z0-9-]*$ ]] || { echo "project-name must match ^[a-z][a-z0-9-]*$" >&2; exit 2; }
[[ "$NS" =~ ^[a-z][a-z0-9]*(\.[a-z][a-z0-9]*)*$ ]] ||
  { echo "top-package must be dot-separated parts of lowercase letters/digits, e.g. acme or com.acme" >&2; exit 2; }
NS_PATH="${NS//.//}" # com.acme -> com/acme (source folders)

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

[ -f scripts/agents.conf ] || cp scripts/agents.conf.example scripts/agents.conf
echo "Created scripts/agents.conf (gitignored): map tiers to your agent CLIs there."

echo "Placeholders left to fill (by hand or while planning):"
grep -rnoI --exclude-dir=.git --exclude-dir=.qlot --exclude-dir=.github --exclude-dir=.claude --exclude-dir=.agents \
  --exclude=README.md --exclude=init.sh --exclude=prd-template.md -e "${O}[^}]*${C}" . |
  grep -vF '$'"$O" | sort -u || echo "  none"
