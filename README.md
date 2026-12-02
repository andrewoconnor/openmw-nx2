# openmw-nx2

[OpenMW](https://openmw.org), the open-source engine for Morrowind, for Nintendo Switch 2 homebrew
under kaiHEN. It's built with the [Ounce devkit](https://github.com/ouncebrew/ounce-devkit).

It's an unofficial port. The OpenMW project doesn't make or support it.

## Status

- **Engine:** OpenMW 0.51.0 with OpenSceneGraph and OpenGL 4.6, through Zink on OunceVK (Mesa NVK).
- **Tested:** a new game through the tutorial, saving and loading, Seyda Neen and Vivec. Mods and
  long play sessions have not been tested.
- **Display:** the game draws at 1920x1080. In handheld mode it runs at up to 120 Hz with variable
  refresh (VRR).
- **Performance:** in a benchmark at a Vivec waterfront, in handheld mode, the game runs at 76 frames
  per second with the default settings below. See [Performance](#performance).
- **Code:** the engine is [andrewoconnor/openmw-nx](https://github.com/andrewoconnor/openmw-nx),
  branch `switch2`, in `openmw/`. It's a fork of the Switch 1 port of OpenMW 0.51 by Seamus McGrath.
  `openmw/switch/README.md` describes the port.

`docs/HANDOFF.md` records what has been measured and decided, and what comes next.
`docs/RESEARCH.md` is the original plan.

## Performance

The benchmark (`bench/data`, `nx2bench`) loads a save at a Vivec waterfront, waits 10 seconds, and
turns the player twice in 60 seconds. All figures are in handheld mode, where the CPU runs at
1100 MHz and the GPU at 561 MHz, at 1920x1080 and 120 Hz with VRR.

### Base settings

The build sets these by default. Your own `settings.cfg` overrides them.

- **Video:** 1920x1080, `antialiasing = 2`.
- **Camera:** `viewing distance = 7168`.
- **Terrain:** `distant terrain = true`.
- **Water:** `shader = true`, `refraction = false`, `reflection detail = 2` (terrain and buildings),
  `rtt size = 512`, `small feature culling pixel size = 40`.
- **Shaders:** `lighting method = shaders`, `maximum light distance = 4096`,
  `antialias alpha test = true`.
- **Shadows:** `enable shadows = true`, from objects, actors and the player, not terrain;
  `number of shadow maps = 2`, `maximum shadow map distance = 4096`,
  `shadow map resolution = 2048`, `shadow update interval = 2`.
- **Navigator:** `enable nav mesh disk cache = true`, `write to navmeshdb = false`,
  `min update interval ms = 5000`.
- **Input:** `camera y multiplier = 0.66`.

With these and a `navmesh.db` made on a PC (see `dist/INSTALL.txt`), the benchmark runs at 76 fps.
99% of frames take under 16.5 ms.

### Improvements

Each was measured on its own, against the run before it:

| Change | Effect |
| --- | --- |
| 120 Hz with VRR | The frame rate goes above 60 and varies smoothly. |
| Refraction off | 62 to 76 fps. Refraction cost 3.7 ms a frame on the GPU. |
| `-O3` | The main and draw threads got 8–14% faster. |
| OunceVK: GPU-marker checks (`patches/ouncevk/0001`) | The draw thread spends 1.7 ms a frame less on GPU-service requests. |
| `navmesh.db` made on a PC, read-only | Loading is 1.8 s faster. 83% of the tiles come from the file. |
| `min update interval ms = 5000` | Turning banners no longer keep a CPU core busy rebuilding navmesh tiles. |
| Shadows on, before the fixes below | 76 to 63 fps. |
| OunceVK: compressed colour render targets (`patches/ouncevk/0004`) | With shadows, 63 to 70 fps. The GPU stops being the limit. |
| Shadow map reuse, every second frame | With shadows, 70 to 80 fps. |
| MSAA 2x, alpha-to-coverage and 2048 shadow maps | 80 to 76 fps. MSAA 4x runs at 67 fps instead. |

The main thread and the GPU now take about the same time per frame. `openmw/switch/README.md`
describes the engine changes, and `docs/HANDOFF.md` the runs behind these figures.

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

The build uses its own OunceVK, with the fixes in `patches/ouncevk`. The first time
`scripts/container.sh` runs, it builds OunceVK with `scripts/build-ouncevk.sh` into
`build/ouncevk/pkg`, and installs that package in the build image. It builds it again when the
script or a patch changes.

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

Builds on `master` save their Docker layers and ccache, and pull requests reuse them. The OunceVK
package is cached by the contents of `scripts/build-ouncevk.sh` and `patches/ouncevk`.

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
- libounce and libkaihen, by release and SHA-256.

`scripts/build-ouncevk.sh` pins OunceVK's source by commit and SHA-256. That commit is OunceVK's
release 20261123.1. The patches in `patches/ouncevk` change it:
- `0001`: a check whether GPU work has finished reads the GPU's marker in memory before it asks the
  GPU service. It saved the draw thread about 1.7 ms a frame.
- `0002` and `0003`: the driver counts compressed memory, for the profile log and for
  `ouncevk_profile_read`. The game logs the count when it quits.
- `0004`: NVK reports host image copies as slower for images that could be compressed. Zink then
  stops asking for host copies on colour render targets, and those targets are compressed. With
  shadows on, this took the benchmark from 63 to 70 fps, and the GPU stopped being the limit.

To change a patch, apply the series to a clone of OunceVK at that commit, commit the change, and
write the series again with `git format-patch --zero-commit --no-signature`.

`packages.lock` lists every devkitPro package in the image, and the image build fails if the installed
packages differ from it. To update the lock after a change:

    sed '/packages.lock/,$d' Dockerfile | podman build -t openmw-nx2-nolock -f - .
    podman run --rm openmw-nx2-nolock dkp-pacman -Q > packages.lock

## Licenses

This repository is under the MIT license (`LICENSE`). The builds contain OpenMW, under GPL-3.0, and
the libraries listed in `dist/THIRD-PARTY.txt`. `scripts/package.sh` puts their license texts in
the package, along with `SOURCE.txt`, which says where the source of each part is.
