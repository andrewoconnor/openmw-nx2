# openmw-nx2

OpenMW for Nintendo Switch 2 homebrew, built with the
[Ounce devkit](https://github.com/ouncebrew/ounce-devkit).

The engine is [andrewoconnor/openmw-nx](https://github.com/andrewoconnor/openmw-nx) on the `switch2`
branch, in `openmw/`. It is a fork of the Switch 1 port of OpenMW 0.51 by Seamus McGrath. For now it
renders with OpenSceneGraph and OpenGL, through Zink on OunceVK. `docs/RESEARCH.md` explains the plan.

## Build

You need Podman or Docker. The build container needs at least 12 GB of memory to link OpenMW.

1. Get the submodules:

       git submodule update --init

2. Build the Ounce examples, `vulkan-clear.nro` and `gles-triangle.nro`, into `build/examples`:

       scripts/container.sh scripts/build-examples.sh

3. Build OpenMW into `build/openmw`:

       JOBS=3 scripts/container.sh scripts/build-openmw.sh

   Copy the contents of `build/openmw/sdcard` to the root of the SD card. `openmw/switch/README.md`
   explains how to install the game data.

## Toolchain versions

`Dockerfile` pins the devkitPro base image by digest, and libounce, OunceVK and libkaihen by release
and SHA-256. `packages.lock` lists every devkitPro package in the image. The image build fails if the
installed packages differ from it. To update the lock after a change:

    sed '/packages.lock/,$d' Dockerfile | podman build -t openmw-nx2-nolock -f - .
    podman run --rm openmw-nx2-nolock dkp-pacman -Q > packages.lock
