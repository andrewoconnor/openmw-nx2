#!/bin/sh
set -eu

root="$(cd "$(dirname "$0")/.." && pwd)"
engine="${CONTAINER_ENGINE:-$(command -v podman >/dev/null 2>&1 && echo podman || echo docker)}"
image="${IMAGE:-openmw-nx2-devkit}"

"$root/scripts/build-ouncevk.sh" >/dev/null
"$engine" build -q -t "$image" "$root" >/dev/null

tty=
[ -t 0 ] && tty=-it
exec "$engine" run --rm $tty \
    -v "$root:/work" -w /work \
    -e JOBS="${JOBS:-}" \
    "$image" "$@"
