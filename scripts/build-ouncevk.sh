#!/bin/sh
set -eu

root="$(cd "$(dirname "$0")/.." && pwd)"
engine="${CONTAINER_ENGINE:-$(command -v podman >/dev/null 2>&1 && echo podman || echo docker)}"

commit=97d70925dcd8ccab07f308e9dfd0ee5812e4a01c
sha256=1f9580a816e3aec5bff4015a6d3abbc929a2f4b5c9d3e5f379c5c2ada9b3627c
patch_level=nx3
version=20261123.1.$patch_level

work="$root/build/ouncevk"
archive="$work/ouncevk-$commit.tar.gz"
source="$work/src"
package="$work/pkg/ouncevk-$version-1-any.pkg.tar.zst"
stamp="$work/pkg/stamp"

checksum() {
    if command -v sha256sum >/dev/null 2>&1; then sha256sum "$@"; else shasum -a 256 "$@"; fi
}

inputs="$(cat "$0" "$root"/patches/ouncevk/*.patch | checksum | cut -d' ' -f1)"
if [ -f "$package" ] && [ "$(cat "$stamp" 2>/dev/null)" = "$inputs" ]; then
    echo "build-ouncevk: $package is already built"
    exit 0
fi

mkdir -p "$work"
if [ ! -f "$archive" ]; then
    curl -fsSL -o "$archive.part" "https://github.com/ouncebrew/ouncevk/archive/$commit.tar.gz"
    mv "$archive.part" "$archive"
fi
echo "$sha256  $archive" | checksum -c - >/dev/null

rm -rf "$source" "$work/pkg"
mkdir -p "$source" "$work/pkg"
tar -xzf "$archive" -C "$source" --strip-components=1
for patch in "$root"/patches/ouncevk/*.patch; do
    patch -d "$source" -p1 --forward --quiet < "$patch"
done

"$engine" build -t openmw-nx2-ouncevk-toolchain "$source/switch2/toolchain"
"$engine" build -f "$source/packaging/Dockerfile" \
    -t openmw-nx2-ouncevk-package \
    --build-arg TOOLCHAIN_IMAGE=openmw-nx2-ouncevk-toolchain \
    --build-arg VERSION="$version" \
    --build-arg GIT_SHA1="$(echo "$commit" | cut -c1-5)$patch_level" \
    "$source"

container="$("$engine" create openmw-nx2-ouncevk-package /none)"
"$engine" cp "$container:/$(basename "$package")" "$package"
"$engine" rm "$container" >/dev/null

test -f "$package"
echo "$inputs" > "$stamp"
echo "build-ouncevk: built $package"
