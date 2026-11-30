#!/bin/sh
set -eu

root="$(cd "$(dirname "$0")/.." && pwd)"
exec bash "$root/openmw/switch/build.sh" --switch2 "$@" "$root/build/openmw"
