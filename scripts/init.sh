#!/usr/bin/env bash
# Fills the template placeholders after copying this folder into a new project.
#   scripts/init.sh <project-name> <top-namespace>
#   scripts/init.sh acme-shop acme
# <project-name>: lowercase, digits and dashes (used for jar, service and AWS names).
# <top-namespace>: the Polylith :top-namespace (lowercase letters/digits, no dashes).
# Remaining {{...}} markers (e.g. {{MAIN_NS}}, {{DOMAIN}}) are listed at the end
# for you to fill in by hand or during planning.
set -euo pipefail
NAME="${1:?usage: $0 <project-name> <top-namespace>}"
NS="${2:?usage: $0 <project-name> <top-namespace>}"
[[ "$NAME" =~ ^[a-z][a-z0-9-]*$ ]] || { echo "project-name must match ^[a-z][a-z0-9-]*$" >&2; exit 2; }
[[ "$NS" =~ ^[a-z][a-z0-9]*$ ]] || { echo "top-namespace must match ^[a-z][a-z0-9]*$" >&2; exit 2; }

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
mapfile -t files < <(grep -rlI --exclude-dir=.git --exclude-dir=node_modules \
  -e '{{PROJECT_NAME}}' -e '{{TOP_NS}}' . || true)
for f in "${files[@]}"; do
  sed -i -e "s/{{PROJECT_NAME}}/$NAME/g" -e "s/{{TOP_NS}}/$NS/g" "$f"
done
echo "Filled {{PROJECT_NAME}}=$NAME and {{TOP_NS}}=$NS in ${#files[@]} files."

[ -f scripts/agents.conf ] || cp scripts/agents.conf.example scripts/agents.conf
echo "Created scripts/agents.conf (gitignored): map tiers to your agent CLIs there."

echo "Placeholders left to fill (by hand or while planning):"
grep -rnoI --exclude-dir=.git --exclude-dir=node_modules -e '{{[^}]*}}' . |
  grep -v -e '^./scripts/init.sh' -e '^./docs/prd-template.md' -e '^./.claude/' | sort -u || echo "  none"
