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

`scripts/build-openmw.sh` runs the host tests first and the audit last. CI runs every step on each push
(`.github/workflows/build.yml`).

## Benchmark

`bench/data` is a Lua mod that makes runs repeatable. After a save is loaded, it levels the camera,
waits 10 s, turns the player two full circles over 60 s, and quits. It writes `nx2bench: start` and
`nx2bench: end` to the log.

1. Copy the contents of `bench/data` to `sdmc:/switch/openmw/data/`.
2. Add `content=nx2bench.omwscripts` to `sdmc:/switch/openmw/config/openmw.cfg`.
3. Set `OPENMW_OSG_STATS_FILE` and `OPENMW_OSG_STATS_LIST` in `environment.txt` (see
   `openmw/switch/README.md`).
4. Load a save and leave the controls alone until the game quits.
5. Copy `openmw.log` and `osg_stats.txt` to a folder, then run `scripts/analyze-run.py <folder>...`.

Remove the `content=` line to play normally again.

## File system safety

kaiHEN gives homebrew full access to the system, including the NAND. These checks limit what this
project's programs can touch:

- **Write guard.** OpenMW can only create, delete, rename or write files in its own folders on the SD
  card, plus the graphics driver's profile log, `sdmc:/config/ouncevk/profile.log`. The game data and
  everything else are read-only to it. The guard covers all code in the program.
  `openmw/switch/README.md` lists the folders.
- **Policy tests.** `scripts/test-host.sh` tests the write rules on Linux with AddressSanitizer and
  UndefinedBehaviorSanitizer. The tests cover `..`, `\`, `:`, upper case, trailing dots and spaces,
  repeated slashes and very deep paths.
- **Binary audit.** `scripts/audit-elf.sh` checks each linked program. It fails when the program:
  - contains a file system opener other than the SD card's, such as for NAND partitions, save data or
    system data;
  - contains any other privileged system function, such as for content, tickets, fuses, settings,
    clocks, power or process memory;
  - contains a libounce or libkaihen function that is not in `security/platform-api.allow`;
  - calls a file system function without going through the write guard (OpenMW only);
  - includes a library that calls file system or IPC services directly and is not in
    `security/raw-ipc.allow` (OpenMW only).
- **Audit tests.** `scripts/test-audit.sh` builds small programs that break these rules, and checks
  that the audit rejects each one. They are never run.

To accept a new platform function after reviewing it, rebuild the allowlist from all the programs:

    scripts/container.sh scripts/audit-elf.sh --update-allowlist build/openmw/openmw.elf build/examples/*/*.elf

The Ounce examples are unmodified and have no write guard. The audit checks them. Each writes its log
to the root of the SD card, such as `sdmc:/vulkan-clear.log`. The graphics driver writes its shader
cache to `sdmc:/config/ouncevk`.

## Toolchain versions

`Dockerfile` pins the devkitPro base image by digest, and libounce and libkaihen by release and SHA-256.
`packages.lock` lists every devkitPro package in the image. The image build fails if the installed
packages differ from it. To update the lock after a change:

    sed '/packages.lock/,$d' Dockerfile | podman build -t openmw-nx2-nolock -f - .
    podman run --rm openmw-nx2-nolock dkp-pacman -Q > packages.lock

## OunceVK

OunceVK is built from source, at the commit and SHA-256 that `scripts/build-ouncevk.sh` names, with
the patches in `patches/ouncevk/`:

- `0001`: OunceVK's EGL driver starts Mesa's glthread when `mesa_glthread=true`. It moves Mesa's work off
  the thread that draws.
- `0002`: Mesa's worker threads get the priority of the thread that created them, in place of the
  lowest one.

`scripts/container.sh` runs `scripts/build-ouncevk.sh` first. It builds the package
`build/ouncevk/pkg/ouncevk-<version>.nx2.<n>-1-any.pkg.tar.zst` once, with OunceVK's own toolchain
image and packaging, and the image installs it. The driver reports itself as `Mesa 26.2.2
(git-97d70nx2.2)` in the game's log. The patches are meant for
[ouncebrew/ouncevk](https://github.com/ouncebrew/ouncevk).
