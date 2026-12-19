#!/usr/bin/env bash
# Builds a project's binary for the EC2 instance inside an Amazon Linux 2023
# container (podman or docker), so it runs on the instance's older glibc.
# Writes projects/<project>/bin/<binary> (the same path as scripts/gate.sh --release)
# and prints that path as the last line.
#
#   extras/deploy-ec2/build-release.sh              # the server project
#   extras/deploy-ec2/build-release.sh hello-cli    # any folder under projects/
#   extras/deploy-ec2/build-release.sh --clean      # remove the image and target/deploy/
#
# Needs .qlot/ (qlot install). The first run builds the image, compiling SBCL
# (about 10 minutes; one image of about 210 MB is kept); compiled libraries stay in target/deploy/home/.
set -euo pipefail

default_project="{{SERVER_PROJECT}}" # own variable: see deploy.sh
PROJECT="${1:-${APP_PROJECT:-$default_project}}"
HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
cd "$ROOT"

ENGINE="${CONTAINER_ENGINE:-$(command -v podman || command -v docker || true)}"
[ -n "$ENGINE" ] || { echo "Install podman or docker to build the release binary." >&2; exit 2; }
SBCL_VERSION="$(awk '$1 == "sbcl" {print $2}' .lisp-versions)"
IMAGE="deploy-build:sbcl-$SBCL_VERSION"

remove_build_stage() { # only images carrying this kit's label: never other dangling images
  "$ENGINE" image prune -f --filter "label=deploy-build-stage=sbcl" >/dev/null 2>&1 || true
}

if [ "$PROJECT" = "--clean" ]; then
  "$ENGINE" rmi "$IMAGE" 2>/dev/null || true
  remove_build_stage
  "$ENGINE" rmi docker.io/library/amazonlinux:2023 2>/dev/null || true # kept if other images use it
  rm -rf target/deploy
  echo "Removed $IMAGE, its build stage and target/deploy/."
  exit 0
fi

[ -f .qlot/setup.lisp ] || { echo "No .qlot/ here: run 'qlot install' first." >&2; exit 2; }
[ -d "projects/$PROJECT" ] || { echo "No projects/$PROJECT/ (set APP_PROJECT or pass a project)." >&2; exit 2; }
TOP="$(sed -n 's/.*:top-package "\([^"]*\)".*/\1/p' workspace.sexp)"
SYSTEM="$TOP.projects.$PROJECT"

# Files written to the mounted repo must belong to you, not to root.
case "$(basename "$ENGINE")" in
  podman) USER_OPTS=(--userns=keep-id) ;;
  *) USER_OPTS=(--user "$(id -u):$(id -g)") ;;
esac

mkdir -p target/deploy/home
if ! "$ENGINE" image exists "$IMAGE" 2>/dev/null && ! "$ENGINE" image inspect "$IMAGE" >/dev/null 2>&1; then
  echo "Building $IMAGE: compiles SBCL once, about 10 minutes (log: target/deploy/image.log)" >&2
fi
# A changed SBCL version needs new pins in build.Containerfile (the checksum check fails).
if ! "$ENGINE" build --platform linux/amd64 --build-arg "SBCL_VERSION=$SBCL_VERSION" \
     -t "$IMAGE" -f "$HERE/build.Containerfile" "$HERE" > target/deploy/image.log 2>&1; then
  tail -n 40 target/deploy/image.log >&2
  remove_build_stage
  exit 1
fi
remove_build_stage

rm -rf "projects/$PROJECT/bin"
"$ENGINE" run --rm --platform linux/amd64 "${USER_OPTS[@]}" \
  -v "$ROOT:/src:z" -w /src -e HOME=/src/target/deploy/home "$IMAGE" \
  bash -c "scripts/lisp.sh sbcl '(ws:build \"$SYSTEM\")'"

mapfile -t bins < <(find "projects/$PROJECT/bin" -maxdepth 1 -type f -perm -u+x 2>/dev/null)
[ "${#bins[@]}" -eq 1 ] ||
  { echo "Expected one binary in projects/$PROJECT/bin/, found ${#bins[@]} (log: target/check/)." >&2; exit 1; }

# The binary must find every library it links in the instance's OS.
if "$ENGINE" run --rm --platform linux/amd64 -v "$ROOT:/src:z,ro" -w /src "$IMAGE" \
     ldd "${bins[0]}" | grep 'not found'; then
  echo "The binary needs libraries Amazon Linux 2023 does not have (above)." >&2
  exit 1
fi
echo "${bins[0]}"
