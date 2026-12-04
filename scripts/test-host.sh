#!/bin/sh
set -eu

root="$(cd "$(dirname "$0")/.." && pwd)"
out="$root/build/host"
mkdir -p "$out"

for level in -O0 -O2; do
    cc -std=c11 $level -g -Wall -Wextra -Werror \
        -fsanitize=address,undefined -fno-sanitize-recover=all -fno-omit-frame-pointer \
        -I "$root/openmw/switch/compat/include" \
        "$root/openmw/switch/compat/nxfspolicy.c" \
        "$root/openmw/switch/tests/nxfspolicy_test.c" \
        -o "$out/nxfspolicy_test$level"
    "$out/nxfspolicy_test$level"
done
