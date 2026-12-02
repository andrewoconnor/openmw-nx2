# openmw-nx2

[OpenMW](https://openmw.org), the open-source engine for Morrowind, for Nintendo Switch 2 homebrew
under kaiHEN. It's built with the [Ounce devkit](https://github.com/ouncebrew/ounce-devkit).

It's an unofficial port. The OpenMW project doesn't make or support it.

## Status

- **Engine:** OpenMW 0.51.0 with OpenSceneGraph and OpenGL 4.6, through Zink on OunceVK (Mesa NVK).
- **Tested:** a new game through the tutorial, saving and loading, Seyda Neen and Vivec. Mods and
  long play sessions have not been tested.
- **Display:** the game draws at 1920x1080. On the console's own screen it runs at up to 120 Hz with
  variable refresh (VRR).
- **Performance:** in a benchmark at a Vivec waterfront, on the console's own screen, the game ran at
  64–91 frames per second. That was with view distance 7168, distant terrain, and water reflections of
  buildings, without refraction.
- **Code:** the engine is [andrewoconnor/openmw-nx](https://github.com/andrewoconnor/openmw-nx),
  branch `switch2`, in `openmw/`. It's a fork of the Switch 1 port of OpenMW 0.51 by Seamus McGrath.
  `openmw/switch/README.md` describes the port.

`docs/HANDOFF.md` records what has been measured and decided, and what comes next.
`docs/RESEARCH.md` is the original plan.

## Install

1. Download `openmw-nx2-<version>.zip` from the
   [latest release](https://github.com/andrewoconnor/openmw-nx2/releases/latest), and extract it. The
   release's `.elf.zst` file isn't needed for playing.
2. Copy its `switch` folder to the root of the SD card.
3. Copy your Morrowind folder, the one with `Morrowind.ini` and `Data Files` in it, into
   `switch/openmw` on the card.
4. On the Switch 2, open the homebrew menu by holding R while starting a game, and start OpenMW.

You need your own copy of Morrowind for PC. The Game of the Year Edition, on
[Steam](https://store.steampowered.com/app/22320/) or
[GOG](https://www.gog.com/en/game/the_elder_scrolls_iii_morrowind_goty_edition), includes both
expansions. No game files come with the build. `INSTALL.txt` in the zip has more detail.

To update, copy the `switch` folder from a newer release over the old one. Your saves and settings
are kept.

## Build

You need Podman or Docker. The build container needs at least 12 GB of memory to link OpenMW.

1. Get the submodules:

       git submodule update --init

2. Build the Ounce examples, `vulkan-clear.nro` and `gles-triangle.nro`, into `build/examples`:

       scripts/container.sh scripts/build-examples.sh

3. Build OpenMW into `build/openmw`. This runs the host tests first and the ELF audit last:

       JOBS=3 scripts/container.sh scripts/build-openmw.sh

4. Package it as `build/release/openmw-nx2-<commit>.zip`, with `INSTALL.txt`, the license texts and
   `SOURCE.txt`:

       scripts/container.sh scripts/package.sh

CI (`.github/workflows/build.yml`) runs every step for pull requests and for pushes to `master`, on
GitHub's arm64 runners. It uploads two artifacts:
- `openmw-nx2-<version>`, the package;
- `openmw-nx2-<version>-elf`, with `openmw-nx2-<version>.elf.zst`: the ELF with debug information,
  which profiles and crash logs need.

The version is the commit, or the tag for a release.

Builds on `master` save their Docker layers and ccache, and pull requests reuse them.

## Releasing

1. Publish a GitHub release with a new tag named after the date, such as `20261202`. For a second
   release on the same day, use `20261202.2`, then `20261202.3`.
2. CI builds the tagged commit and attaches two files to the release:
   - `openmw-nx2-<version>.zip`, for players;
   - `openmw-nx2-<version>.elf.zst`, which is needed to read crash logs and profiles from that
     release.

CI rejects tags in any other format.

## Benchmark

`bench/data` is a Lua mod that makes runs repeatable. After a save loads, it:
1. levels the camera;
2. waits 10 s;
3. turns the player two full circles over 60 s;
4. quits.

It writes `nx2bench: start` and `nx2bench: end` to the log.

To run it:
1. Copy the contents of `bench/data` to `sdmc:/switch/openmw/data/`.
2. Add `content=nx2bench.omwscripts` to the end of `sdmc:/switch/openmw/config/openmw.cfg`.
3. Set `OPENMW_OSG_STATS_FILE` and `OPENMW_OSG_STATS_LIST` in `sdmc:/switch/openmw/environment.txt`.
   See `openmw/switch/README.md`, and leave out `gpu`.
4. Load a save, and leave the controls alone until the game quits.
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
  UndefinedBehaviorSanitizer.
- **Binary audit.** `scripts/audit-elf.sh` checks each linked program. It fails when the program:
  - contains a file system opener other than the SD card's, such as for NAND partitions, save data or
    system data;
  - contains any other privileged system function, such as for content, tickets, fuses, settings,
    clocks, power or process memory;
  - contains a libounce or libkaihen function that isn't in `security/platform-api.allow`;
  - calls a file system function without going through the write guard;
  - includes a library that calls file system or IPC services directly and isn't in
    `security/raw-ipc.allow`.
- **Audit tests.** `scripts/test-audit.sh` builds small programs that break these rules, and checks
  that the audit rejects each one. They are never run.

To accept a new platform function after reviewing it, rebuild the allowlist from all the programs:

    scripts/container.sh scripts/audit-elf.sh --update-allowlist build/openmw/openmw.elf build/examples/*/*.elf

The Ounce examples are unmodified and have no write guard. The audit checks them. Each writes its log
to the root of the SD card, such as `sdmc:/vulkan-clear.log`.

## Toolchain versions

`Dockerfile` pins:
- the devkitPro base image, by digest;
- libounce, OunceVK and libkaihen, by release and SHA-256.

`packages.lock` lists every devkitPro package in the image, and the image build fails if the installed
packages differ from it. To update the lock after a change:

    sed '/packages.lock/,$d' Dockerfile | podman build -t openmw-nx2-nolock -f - .
    podman run --rm openmw-nx2-nolock dkp-pacman -Q > packages.lock

## Licenses

This repository is under the MIT license (`LICENSE`). The builds contain OpenMW, under GPL-3.0, and
the libraries listed in `dist/THIRD-PARTY.txt`. `scripts/package.sh` puts their license texts in
the package, along with `SOURCE.txt`, which says where the source of each part is.
