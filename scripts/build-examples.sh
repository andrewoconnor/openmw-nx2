#!/bin/sh
set -eu

root="$(cd "$(dirname "$0")/.." && pwd)"
out="$root/build/examples"
mkdir -p "$out"

for example in vulkan-clear gles-triangle; do
    work="$out/$example"
    rm -rf "$work"
    cp -R "$root/extern/ounce-devkit/examples/$example" "$work"
    make -C "$work"
    cp "$work/$example.nro" "$out/"
done

ls -l "$out"/*.nro

"$root/scripts/audit-elf.sh" "$out"/*/*.elf
