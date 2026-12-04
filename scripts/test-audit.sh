#!/bin/sh
set -eu

root="$(cd "$(dirname "$0")/.." && pwd)"
out="$root/build/audit-tests"
rm -rf "$out"
mkdir -p "$out"

for program in bis unguarded; do
    mkdir -p "$out/$program/source"
    cp "$root/extern/ounce-devkit/examples/vulkan-clear/Makefile" "$out/$program/"
    cp "$root/tests/audit/$program.c" "$out/$program/source/main.c"
    make -s -C "$out/$program" >/dev/null
done

. "$DEVKITPRO/switch2vars.sh"
aarch64-none-elf-gcc $CFLAGS $CPPFLAGS -c "$root/tests/audit/rawfs.c" -o "$out/rawfs.o"
aarch64-none-elf-ar rcs "$out/librawfs.a" "$out/rawfs.o"
mkdir -p "$out/link/CMakeFiles/openmw.dir"
echo "aarch64-none-elf-g++ -o openmw.elf $out/librawfs.a" > "$out/link/CMakeFiles/openmw.dir/link.txt"

expect_failure() {
    expected="$1"
    shift
    if output="$("$root/scripts/audit-elf.sh" "$@" 2>&1)"; then
        echo "test-audit: FAIL: audit passed: $*"
        exit 1
    fi
    case "$output" in
        *"$expected"*) echo "test-audit: ok: $expected" ;;
        *) echo "test-audit: FAIL: expected '$expected', got: $output"; exit 1 ;;
    esac
}

expect_failure "privileged platform functions: fsOpenBisFileSystem" "$out/bis/bis.elf"
expect_failure "calls fsFsCreateFile without the write guard" --guarded "$out/unguarded/unguarded.elf"
expect_failure "librawfs.a uses filesystem or IPC services directly: fsFsOpenFile" \
    --link-command "$out/link/CMakeFiles/openmw.dir/link.txt" "$root/build/examples/vulkan-clear/vulkan-clear.elf"
expect_failure "no link command" --link-command "$out/missing.txt" "$root/build/examples/vulkan-clear/vulkan-clear.elf"
