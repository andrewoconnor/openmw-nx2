#!/bin/sh
set -eu

root="$(cd "$(dirname "$0")/.." && pwd)"
build="$root/build/openmw"
git() { command git -c safe.directory='*' "$@"; }

revision="$(git -C "$root" rev-parse --short=10 HEAD)"
engine="$(git -C "$root/openmw" rev-parse HEAD)"
ouncevk="$(sed -n 's/^commit=//p' "$root/scripts/build-ouncevk.sh")"
version="${VERSION:-$revision}"
stage="$root/build/release/openmw-nx2-$version"
zip="$root/build/release/openmw-nx2-$version.zip"

rm -rf "$stage" "$zip"
mkdir -p "$stage/licenses"
cp -R "$build/sdcard/switch" "$stage/"
cp "$root/dist/INSTALL.txt" "$stage/INSTALL.txt"
cp "$root/openmw/LICENSE" "$stage/LICENSE.txt"

licenses="$stage/licenses"
cp "$root/dist/THIRD-PARTY.txt" "$root"/dist/licenses/* "$licenses/"
mkdir -p "$licenses/ouncevk" "$licenses/libounce"
cp "$DEVKITPRO"/portlibs/switch2/share/licenses/ouncevk/* "$licenses/ouncevk/"
cp "$DEVKITPRO"/libounce/licenses/* "$licenses/libounce/"
for package in bzip2 freetype libjpeg-turbo libpng zlib; do
    mkdir -p "$licenses/$package"
    cp "$DEVKITPRO/portlibs/switch/licenses/switch-$package"/* "$licenses/$package/"
done
copy() {
    mkdir -p "$licenses/$1"
    cp "$2" "$licenses/$1/"
}
copy openscenegraph "$build/extern/fetched/osg/LICENSE.txt"
copy mygui "$build/extern/fetched/mygui/COPYING.MIT"
copy bullet "$build/extern/fetched/bullet/LICENSE.txt"
copy recastnavigation "$build/extern/fetched/recastnavigation/License.txt"
copy yaml-cpp "$build/extern/fetched/yaml-cpp/LICENSE"
copy boost "$build/switch-deps/boost_1_88_0/LICENSE_1_0.txt"
copy icu "$build/switch-deps/icu/LICENSE"
copy osg-ffmpeg-videoplayer "$root/openmw/extern/osg-ffmpeg-videoplayer/License.txt"

notice() {
    mkdir -p "$licenses/$1"
    cat > "$licenses/$1/NOTICE.txt"
    grep -q "Permission" "$licenses/$1/NOTICE.txt"
}
extern="$root/openmw/extern"
sed -n '1,/^#ifndef SOL_HPP/p' "$extern/sol3/sol/sol.hpp" | sed '$d; s|^// \{0,1\}||' | notice sol3
sed -n '/^\/\* ---/,/--- \*\/$/p' "$extern/oics/include/oics/ICSPrerequisites.h" | notice oics
for file in tinyxml.h tinystr.h; do
    sed -n '1,/^\*\//p' "$extern/oics/tinyxml/$file"
done | notice tinyxml
sed -n '/^\/\*\*/,/^ \*\//p' "$extern/Base64/Base64.h" | notice base64

cat > "$stage/SOURCE.txt" <<SOURCE
The source code of OpenMW for Switch 2, version $version:

- The build: https://github.com/andrewoconnor/openmw-nx2, commit $revision
- OpenMW with the Switch port: https://github.com/andrewoconnor/openmw-nx, commit $engine
- OpenSceneGraph, MyGUI, Bullet, Recast, yaml-cpp, SQLite, Boost and ICU: downloaded by the OpenMW
  build at the versions that its CMake files name
- libounce and libkaihen: https://github.com/ouncebrew, the releases that the build's Dockerfile
  names
- OunceVK: https://github.com/ouncebrew/ouncevk, commit $ouncevk, with the patches in
  patches/ouncevk of the build
- SDL 2, FFmpeg, OpenAL Soft, FreeType, HarfBuzz, dav1d, libpng, libjpeg-turbo, zlib, bzip2, lz4 and
  Lua: devkitPro's Switch packages, https://github.com/devkitPro/pacman-packages, at the versions
  below

devkitPro packages in the build image:

$(cat "$root/packages.lock")
SOURCE

(cd "$stage" && zip -r -X -q -9 "$zip" .)
echo "package: $zip"
