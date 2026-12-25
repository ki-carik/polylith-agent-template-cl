#!/usr/bin/env bash
# Brings the template's own files (scripts, workflows, rules, guide) up to date with
# a newer template, keeping your project's changes to them: each file gets a
# three-way merge between the template commit you started from, the newer template
# and your copy. Placeholders are filled with your project's names first.
#
#   scripts/template-update.sh                       # source and commit from .template-version
#   scripts/template-update.sh --from <url|path>     # another template location
#   scripts/template-update.sh --base <commit>       # the template commit you started from
#   scripts/template-update.sh --to <rev>            # update to this template revision (default HEAD)
#
# Needs a clean working tree. It changes files but commits nothing: review with
# `git diff`, resolve any CONFLICT markers, run scripts/gate.sh --release, commit.
# Without .template-version (projects made before it existed) it finds the base by
# comparing the template's history with your first commit.
# Exit 0 when everything merged, 3 when some files have conflicts, 2 on usage errors.
set -euo pipefail
cd "$(dirname "$0")/.."

# What the template owns. Everything else (bricks, specs, README, workspace.sexp,
# qlfile) is yours and never touched.
OWNED=(scripts .agents .claude/settings.json .github/workflows/ci.yml AGENTS.md
       spec/polylith-guide.md spec/batches/TEMPLATE.md docs/browser-testing.md
       docs/prd-template.md extras/deploy-ec2 extras/fetch extras/settings extras/storage
       extras/web)

usage() { sed -n '2,17p' "$0" >&2; exit 2; }
FROM=""; BASE=""; TO=""
while [ $# -gt 0 ]; do
  case "$1" in
    --from) FROM="${2:-}"; shift 2 || usage ;;
    --base) BASE="${2:-}"; shift 2 || usage ;;
    --to) TO="${2:-}"; shift 2 || usage ;;
    *) usage ;;
  esac
done

meta() { [ -f .template-version ] && awk -v k="$1" '$1 == k { print $2; exit }' .template-version || true; }
[ -n "$FROM" ] || FROM="$(meta source)"
[ -n "$FROM" ] || { echo "No template source: pass --from <url|path> (no .template-version here)." >&2; exit 2; }
# The script itself may be new and uncommitted: older projects copy it in first.
[ -z "$(git status --porcelain -- . ':!scripts/template-update.sh')" ] || { echo "Commit or stash your changes first: the update must be reviewable on its own." >&2; exit 2; }

# The project's names, to fill the template's placeholders before comparing.
NAME="$(meta project-name)"
NS="$(meta top-package)"
[ -n "$NS" ] || NS="$(sed -n 's/.*:top-package "\([^"]*\)".*/\1/p' workspace.sexp)"
[ -n "$NAME" ] || NAME="$(sed -n '1s/^# AGENTS\.md — //p' AGENTS.md)"
[ -n "$NAME" ] && [ -n "$NS" ] || { echo "Cannot tell the project name and top package (.template-version, AGENTS.md title, workspace.sexp)." >&2; exit 2; }
O='{{'; C='}}' # built from pieces so this file never contains a placeholder
fill() { sed -e "s|${O}PROJECT_NAME${C}|$NAME|g" -e "s|${O}TOP_NS_PATH${C}|${NS//.//}|g" \
             -e "s|${O}TOP_NS${C}|$NS|g" -e "s|${O}top_ns${C}|$NS|g"; }

WORK=target/template-update
rm -rf "$WORK"; mkdir -p "$WORK/files"
if [ -d "$FROM/.git" ] || [ -f "$FROM/HEAD" ]; then SRC="$(cd "$FROM" && pwd)"
else git clone --quiet "$FROM" "$WORK/src"; SRC="$WORK/src"; fi
tgit() { git -C "$SRC" "$@"; }
TO="$(tgit rev-parse --verify "${TO:-HEAD}^{commit}")"
[ -n "$BASE" ] || BASE="$(meta commit)"

# Without a usable base: the template commit whose files best match the project's
# first commit, among template commits made before it.
find_base() {
  local root when best="" best_score=-1 c score path
  root="$(git rev-list --max-parents=0 HEAD | tail -n 1)"
  when="$(git show -s --format=%cI "$root")"
  while IFS= read -r c; do
    score=0
    while IFS= read -r path; do
      if cmp -s <(tgit show "$c:$path" | fill) <(git show "$root:$path" 2>/dev/null); then score=$((score + 1)); fi
    done < <(tgit ls-tree -r --name-only "$c" -- "${OWNED[@]}")
    if [ "$score" -gt "$best_score" ]; then best="$c"; best_score="$score"; fi
  done < <(tgit rev-list --max-count=40 --before="$when" "$TO")
  [ -n "$best" ] || { echo "No template commit before $when to start from: pass --base." >&2; exit 2; }
  echo "Base: $(tgit log -1 --format='%h %s' "$best") ($best_score files match your first commit)" >&2
  echo "$best"
}
if [ -z "$BASE" ] || ! tgit cat-file -e "$BASE^{commit}" 2>/dev/null; then BASE="$(find_base)"; fi
BASE="$(tgit rev-parse "$BASE")"
write_version() {
  {
    echo "# The template this project came from; scripts/template-update.sh reads and updates it."
    echo "source $FROM"
    echo "commit $TO"
    echo "project-name $NAME"
    echo "top-package $NS"
  } > .template-version
}
if [ "$BASE" = "$TO" ]; then
  echo "Already up to date with $(tgit log -1 --format=%h "$TO")."
  # A project made with GitHub's "Use this template" noted its own address and commit.
  if [ "$(meta source)" != "$FROM" ] || [ "$(meta commit)" != "$TO" ]; then
    write_version; echo "Wrote .template-version (commit it): updates now come from $FROM."
  fi
  exit 0
fi

# Regular files only (no symlinks), with their mode, at a template revision.
files_at() { tgit ls-tree -r "$1" -- "${OWNED[@]}" | awk '$1 != "120000" { print $1 "\t" $4 }'; }
# By the name each file has here: the names of some hold the top package.
declare -A base_mode to_mode original
while IFS=$'\t' read -r mode path; do
  here="${path//"${O}top_ns${C}"/$NS}"; original["$here"]="$path"; base_mode["$here"]="$mode"
done < <(files_at "$BASE")
while IFS=$'\t' read -r mode path; do
  here="${path//"${O}top_ns${C}"/$NS}"; original["$here"]="$path"; to_mode["$here"]="$mode"
done < <(files_at "$TO")

conflicts=0; declare -a report
note() { report+=("$(printf '%-9s %s' "$1" "$2")"); }
install_theirs() { mkdir -p "$(dirname "$1")"; cp "$2" "$1"; [ "${to_mode[$1]}" = 100755 ] && chmod +x "$1" || true; }

mapfile -t paths < <(printf '%s\n' "${!base_mode[@]}" "${!to_mode[@]}" | sort -u)
for path in "${paths[@]}"; do
  b="$WORK/files/base"; t="$WORK/files/theirs"
  if [ -n "${base_mode[$path]:-}" ]; then tgit show "$BASE:${original[$path]}" | fill > "$b"; else : > "$b"; fi
  if [ -n "${to_mode[$path]:-}" ]; then tgit show "$TO:${original[$path]}" | fill > "$t"; fi
  if [ -z "${to_mode[$path]:-}" ]; then                      # removed from the template
    if [ ! -e "$path" ]; then continue
    elif cmp -s "$path" "$b"; then rm -- "$path"; note removed "$path"
    else note kept "$path (removed from the template; you changed it)"; fi
  elif [ -z "${base_mode[$path]:-}" ]; then                   # new in the template
    if [ ! -e "$path" ]; then install_theirs "$path" "$t"; note added "$path"
    elif ! cmp -s "$path" "$t"; then
      if git merge-file -L yours -L none -L template "$path" "$b" "$t"; then note merged "$path"
      else note CONFLICT "$path"; conflicts=$((conflicts + 1)); fi
    fi
  elif cmp -s "$b" "$t"; then continue                        # the template did not change it
  elif [ ! -e "$path" ]; then note kept "$path (you deleted it; the template changed it)"
  elif cmp -s "$path" "$b"; then install_theirs "$path" "$t"; note updated "$path"
  elif cmp -s "$path" "$t"; then continue                      # you already have the new version
  elif git merge-file -L yours -L base -L template "$path" "$b" "$t"; then note merged "$path"
  else note CONFLICT "$path"; conflicts=$((conflicts + 1)); fi
done

write_version

echo "Template $(tgit log -1 --format=%h "$BASE") -> $(tgit log -1 --format='%h %s' "$TO"):"
if [ ${#report[@]} -eq 0 ]; then echo "  nothing to change"; else printf '  %s\n' "${report[@]}"; fi
echo "Next: git diff, resolve CONFLICT markers (<<<<<<< yours ... >>>>>>> template), scripts/gate.sh --release, commit."
[ "$conflicts" -eq 0 ] || exit 3
