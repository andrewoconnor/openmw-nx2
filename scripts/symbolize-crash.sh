#!/bin/sh
set -eu

if [ $# -ne 2 ]; then
    echo "usage: $0 crash.log openmw.elf" >&2
    exit 2
fi

grep -o 'openmw\.elf+0x[0-9a-f]*' "$1" | while read -r location; do
    offset="${location#openmw.elf+}"
    printf '%s  ' "$offset"
    "$DEVKITPRO/devkitA64/bin/aarch64-none-elf-addr2line" -f -C -p -e "$2" "$offset"
done
