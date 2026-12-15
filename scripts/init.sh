#!/usr/bin/env bash
# Fills the template placeholders after copying this folder into a new project.
#   scripts/init.sh <project-name> <top-namespace>
#   scripts/init.sh acme-shop acme
#   scripts/init.sh acme-shop com.acme
# <project-name>: lowercase, digits and dashes (used for jar, service and AWS names).
# <top-namespace>: the Polylith :top-namespace: one or more dot-separated parts of
#   lowercase letters/digits, e.g. acme or com.acme (no dashes). Code then lives in
#   src/acme/... or src/com/acme/... (each dot becomes a folder).
# Remaining placeholders (e.g. MAIN_NS, DOMAIN) are listed at the end for you to
# fill in by hand or during planning. README.md and this script keep their
# placeholder text: they document the template.
set -euo pipefail
NAME="${1:?usage: $0 <project-name> <top-namespace>}"
NS="${2:?usage: $0 <project-name> <top-namespace>}"
[[ "$NAME" =~ ^[a-z][a-z0-9-]*$ ]] || { echo "project-name must match ^[a-z][a-z0-9-]*$" >&2; exit 2; }
[[ "$NS" =~ ^[a-z][a-z0-9]*(\.[a-z][a-z0-9]*)*$ ]] ||
  { echo "top-namespace must be dot-separated parts of lowercase letters/digits, e.g. acme or com.acme" >&2; exit 2; }
NS_PATH="${NS//.//}" # com.acme -> com/acme (source folders)

# Built from pieces so this file never contains (and never rewrites) the placeholders.
O='{{'; C='}}'
P_NAME="${O}PROJECT_NAME${C}"; P_NS="${O}TOP_NS${C}"; P_PATH="${O}TOP_NS_PATH${C}"

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
mapfile -t files < <(grep -rlIF --exclude-dir=.git --exclude-dir=node_modules \
  --exclude=README.md --exclude=init.sh -e "$P_NAME" -e "$P_NS" -e "$P_PATH" . || true)
for f in "${files[@]}"; do
  sed -i -e "s|$P_NAME|$NAME|g" -e "s|$P_PATH|$NS_PATH|g" -e "s|$P_NS|$NS|g" "$f"
done
echo "Filled project name=$NAME and top namespace=$NS in ${#files[@]} files."

[ -f scripts/agents.conf ] || cp scripts/agents.conf.example scripts/agents.conf
echo "Created scripts/agents.conf (gitignored): map tiers to your agent CLIs there."

echo "Placeholders left to fill (by hand or while planning):"
grep -rnoI --exclude-dir=.git --exclude-dir=node_modules --exclude-dir=.github --exclude-dir=.claude --exclude-dir=.agents \
  --exclude=README.md --exclude=init.sh --exclude=prd-template.md -e "${O}[^}]*${C}" . |
  grep -vF '$'"$O" | sort -u || echo "  none"
