#!/usr/bin/env bash
# Installs and tests Nimble Vim on a clean Debian machine in Docker. See tests/linux/README.md.
set -uo pipefail

here="$(cd "$(dirname "$0")" && pwd -P)"
repo="$(cd "$here/../.." && pwd -P)"
starter="${NIMBLEVIM_STARTER:-$repo/../nimblevim-starter}"
image="${NIMBLEVIM_LINUX_IMAGE:-nimblevim-linux}"
name="nimblevim-linux-$$"
out="${NIMBLEVIM_LINUX_OUT:-}"

if [ ! -f "$starter/init.lua" ]; then
  echo "FAIL step: setup: starter config not found at $starter (set NIMBLEVIM_STARTER)" >&2
  exit 2
fi
starter="$(cd "$starter" && pwd -P)"
if [ -z "$out" ]; then
  out="$(mktemp -d "${TMPDIR:-/tmp}/nimblevim-linux.XXXXXX")"
fi
mkdir -p "$out"
out="$(cd "$out" && pwd -P)"

echo "==== build image $image"
if ! docker build ${NIMBLEVIM_LINUX_PLATFORM:+--platform "$NIMBLEVIM_LINUX_PLATFORM"} -t "$image" "$here"; then
  echo "FAIL step: build image"
  exit 1
fi

cleanup() {
  docker rm -f "$name" >/dev/null 2>&1
}
trap cleanup EXIT
trap 'cleanup; exit 130' INT TERM

started=$SECONDS
docker run --rm --name "$name" ${NIMBLEVIM_LINUX_PLATFORM:+--platform "$NIMBLEVIM_LINUX_PLATFORM"} \
  -v "$repo:/src/nimblevim:ro" \
  -v "$starter:/src/nimblevim-starter:ro" \
  -v "$out:/out" \
  -e NIMBLEVIM_LINUX_E2E -e NIMBLEVIM_LINUX_COMMITTED -e NIMBLE_E2E_TIMEOUT \
  "$image" bash /src/nimblevim/tests/linux/inside.sh 2>&1 | tee "$out/run.log"
status=${PIPESTATUS[0]}
echo "-- took $((SECONDS - started))s; screens and logs in $out"
exit "$status"
