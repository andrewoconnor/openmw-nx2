#!/bin/sh
set -eu

root="$(cd "$(dirname "$0")/.." && pwd)"
build="$root/build/openmw"

"$root/scripts/test-host.sh"
bash "$root/openmw/switch/build.sh" --switch2 "$@" "$build"
"$root/scripts/audit-elf.sh" --guarded --link-command "$build/apps/openmw/CMakeFiles/openmw.dir/link.txt" \
    "$build/openmw.elf"
