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
  per second at OpenMW's desktop default view distance, with 2x MSAA and shadows. See
  [Performance](#performance).
- **Code:** the engine is [andrewoconnor/openmw-nx](https://github.com/andrewoconnor/openmw-nx),
  branch `switch2`, in `openmw/`. It's a fork of
  [Seamus McGrath's Switch 1 port of OpenMW 0.51](https://github.com/seamusduncmcgrath/openmw-nx).
  `openmw/switch/README.md` describes the port.

## Performance

The benchmark (`bench/data`, `nx2bench`) loads a save at a Vivec waterfront, waits 10 seconds, and
turns the player twice in 60 seconds. All figures are in handheld mode, where the CPU runs at
1100 MHz and the GPU at 561 MHz, at 1920x1080 and 120 Hz with VRR. The view distance is OpenMW's
desktop default, 7168 units, with 2x MSAA and shadows on.

| Run | Settings | fps | Median | p99 | p99.9 |
| --- | --- | --- | --- | --- | --- |
| T1 | Before the terrain reuse distance, sound preload and staggered shadow maps | 76.9 | 13.2 ms | 16.0 ms | 38.2 ms |
| R1 | With the terrain reuse distance | 75.8 | 13.6 ms | 16.3 ms | 27.5 ms |

The same build varies by about 3 fps between sessions, so smaller differences need repeated runs. The
benchmark has not been run yet with all three on.

A hand-walked run along the Vivec canals (MG1), with all three on, ran at 69.0 fps, with p99 16.9 ms
and 0.4% of frames over 18 ms. Walks are not repeatable, so walking figures compare runs only
roughly.

### Base settings

The build sets these by default. Your own `settings.cfg` overrides them, except the resolution: the
port always draws at 1920x1080.

- **Video:** `antialiasing = 2` (2x MSAA), `vsync mode = 1`.
- **Camera:** `viewing distance = 7168`, OpenMW's desktop default.
- **Terrain:** `distant terrain = true`, `view reuse distance = 512`.
- **Water:** `shader = true`, `refraction = false`, `reflection detail = 2` (terrain and buildings),
  `rtt size = 512`, `small feature culling pixel size = 40`.
- **Shaders:** `lighting method = shaders`, `maximum light distance = 4096`,
  `antialias alpha test = true`.
- **Shadows:** `enable shadows = true`, from objects, actors and the player, not terrain;
  `number of shadow maps = 2`, `maximum shadow map distance = 4096`,
  `shadow map resolution = 2048`, `shadow update interval = 2`, `stagger shadow map updates = true`.
- **Navigator:** `enable nav mesh disk cache = true`, `write to navmeshdb = false`.
- **Sound:** `buffer cache min = 144`, `buffer cache max = 160`, `preload sound effects = true`.
- **Input:** `camera y multiplier = 0.66`.
- **Other:** `[Post Processing] transparent postpass = false`, `[GUI] controller menus = true`,
  `[Lua] gc steps per frame = 25`.

The figures above use a `navmesh.db` made on a PC (see `dist/INSTALL.txt`).

The fork adds three of these settings. Their own defaults keep OpenMW's behaviour; this build turns
them on:
- **`view reuse distance`:** the terrain view is rebuilt only after the camera moves this far. OpenMW
  uses 150.
- **`preload sound effects`:** every sound effect is decoded while the game data loads, which adds
  about 2 s to startup.
- **`stagger shadow map updates`:** with `shadow update interval = 2`, one shadow map renders per
  frame, alternating, instead of both every second frame.

### Optimizations

Each change was measured against the run before it, unless its row says otherwise. The names in
brackets, such as (T1, R1), are the runs compared. "Walking" figures come from hand-walked runs along
the Vivec canals, measured from 5 s after loading.

| Change | Why | Uplift | Source |
| --- | --- | --- | --- |
| 120 Hz with VRR (`165187d37c`, `3248ea5c39`) | The game presented at 60 Hz. | A Vivec walk went from 59.5 fps, at the 60 Hz cap, to 84.1 fps on a different walk. | — |
| `-O3` (`b03861d68e`) | devkitPro's build flags use `-O2`. | The main and draw threads got 8–14% faster. While the GPU was the limit, 61.7 to 62.6 fps (C, O3). | — |
| Refraction off by default (`b03861d68e`) | Refraction cost 3.7 ms a frame on the GPU. | About 62 to 76 fps (D, H). | — |
| OunceVK: GPU-marker checks (`patches/ouncevk/0001`) | Zink checks whether the GPU still uses a buffer before each update, and each check was a GPU-service request: 1.8 ms a frame on the draw thread. | Draw-thread time in requests 13.9% to 1.1%, about 1.7 ms a frame saved; 75.9 to 76.3 fps while the GPU was the limit (H, J). | — |
| Read-only `navmesh.db` (`c5b7eb48eb`, `550102469f`) | The write guard refused SQLite's read-write open, and libnx's `fcntl` fails file locks, so the cache was never read. | Loading 4.8 to 3.0 s; 83% of tiles come from the file (K, K2). | [SQLite `immutable`](https://www.sqlite.org/uri.html#uriimmutable) |
| Navmesh tile reports, snapshots and move scheduling (`78cb52b695`, `d34efcff72`, `3dc0e27a86`; stationary fix in `215f3946be`, 1000 ms default in `dad837fed5`) | A global navmesh version reset OpenMW's skip for unchanged objects; builds read animated geometry outside the lock; each small move rebuilt tiles. An object that stops always commits its final pose. | With the defaults, `min update interval ms = 250` and `moving object max commit interval ms = 1000`: 24.7 to 6.8 rebuilds a second, and the navmesh thread from 92% to 25% (P, Q1). | [OpenMW #4917](https://gitlab.com/OpenMW/openmw/-/issues/4917) |
| OunceVK: compressed colour render targets (`patches/ouncevk/0004`) | NVK reported host image copies as optimal, so Zink asked for them on every colour render target, and NVK turns compression off for those. | With shadows, 63.1 to 69.6 fps; the GPU stopped being the limit (S1, C1). | — |
| Shadow map reuse (`cfd62b2ea3`, `8270b253de` by kartoffels123; fixes in `1b1ee04aba`) | Culling both shadow maps every frame cost about 3 ms on the main thread. | 69.6 to 79.6 fps (C1, SR2). The fixes keep each map at most one frame old, at 79.5 fps (SR3). | [kartoffels-ci/openmw `topic/shadows`](https://github.com/kartoffels-ci/openmw/tree/topic/shadows), after [CHC++](https://www.cg.tuwien.ac.at/research/publications/2008/mattausch-2008-CHC/) (Mattausch et al., 2008) |
| MSAA through the post-processor (`abc12a2596`, simplified in `8ae90e1be8`) | The Switch's EGL has no multisampled windows, and asking for one failed to create the window. | Makes MSAA possible. 2x with alpha-to-coverage and 2048 shadow maps costs 79.5 to 76.0 fps; 4x runs at 67.1 (SR3, AA2, AA4). | — |
| OSG stats kept in memory until quitting (`8da92a262c`) | Benchmark runs wrote the stats to the SD card every 4 MB. | Benchmark runs only: five 50–65 ms stalls per run are gone; p99.9 55.4 to 38.2 ms (Q1, T1). | — |
| Upstream terrain preload fixes (`2c913a3412`, `3bb14b9fd2`) | Preloading started too late for a moving player, and ignored a camera away from the player. | Not measured on their own. | Cherry-picks of [`2c8dfb87`](https://gitlab.com/OpenMW/openmw/-/commit/2c8dfb878ab53ff56b0ed1fae76595307e28efd6) and [`b2dc25ae`](https://gitlab.com/OpenMW/openmw/-/commit/b2dc25aeb32c96df2d7e9e7b308a67b4b2d990c1) |
| Terrain view reuse distance (`c2793ec6a8`; setting in `22e7beaf5f`) | After 30 s idle, the vanity camera moves about 200 units in one frame. Past 150 units the terrain view is rebuilt, and 6 missing chunks were built during culling: an 80–90 ms frame. | Benchmark: that frame is gone; p99.9 38.2 to 27.5 ms, frames over 34 ms 0.2% to 0% (T1, R1). Walking: 3 chunks built during culling in 52 s (W1). | OpenMW's own [`ViewDataMap`](https://gitlab.com/OpenMW/openmw/-/blob/master/components/terrain/viewdata.hpp) comment, which says a larger reuse distance is safe |
| MyGUI vertex buffers as `GL_STREAM_DRAW` (`7282f94814`) | Mesa's threaded context keeps a CPU copy of small non-stream buffers, and fills it on a partial update by reading the buffer back from the GPU. | Walking: draw-thread waits for the GPU from MyGUI, 274 to 0 samples. | [Mesa buffer mapping](https://docs.mesa3d.org/gallium/buffermapping.html), [`zink_resource.c`](https://gitlab.freedesktop.org/mesa/mesa/-/blob/main/src/gallium/drivers/zink/zink_resource.c) |
| Terrain blendmap mipmaps built on the CPU (`7282f94814`) | Mesa built mipmaps for the `GL_ALPHA` blendmaps on the CPU, reading each texture back from the GPU. | Walking: waits from mipmap generation, 176 to 6 samples. With the MyGUI change, p99 26.3 to 18.3 ms (W1, W2). | [`osg::Image::setMipmapLevels`](https://github.com/openscenegraph/OpenSceneGraph/blob/master/include/osg/Image) |
| FFmpeg: demuxer from the file extension, no stream info scan (`2e256140a8`, `29c9590eed`) | Each sound load ran every format's probe. | Walking: format checks per slow sound load, 15 to 8 ms (W2, W3). | Cherry-picks of [`690395d9`](https://gitlab.com/OpenMW/openmw/-/commit/690395d909ea6d088454d994a1d2802b6aafa41a) and [`6c985d47`](https://gitlab.com/OpenMW/openmw/-/commit/6c985d47c92b4d8a8f0969161927ff8357632001) |
| FFmpeg: WAV stream probe ends after the first packet (`e704f32e7e`) | For 16-bit PCM, FFmpeg's WAV demuxer probes the samples for another codec, running every demuxer's probe each time its buffer doubled, up to 64 KiB. In the sound preload this was 62% of the time. | Sound preload 5.83 to 2.08 s, and startup 17.1 to 14.7 s (SC1, PR1). Format checks in the preload, 1,777 to 112 samples. | [FFmpeg `wavdec.c`](https://github.com/FFmpeg/FFmpeg/blob/release/7.1/libavformat/wavdec.c) and [`demux.c`](https://github.com/FFmpeg/FFmpeg/blob/release/7.1/libavformat/demux.c) |
| Sound effect preload (`d64a9f8ab2`; trimmed in `9e509b9ac7`, setting in `22e7beaf5f`) | The first play of each sound decoded it on the main thread, 37–60 ms. | Walking: no sounds loaded during play; frames over 34 ms, 7 to 4 (W3, P1). Costs 2.1 s of startup and 43 MiB, after the WAV probe fix (5.8 s before). | Upstream's sound head cache and warm queue, [`9ec49cfb`](https://gitlab.com/OpenMW/openmw/-/commit/9ec49cfb4709cbfd8f14e97f5b9a558b71b8184f) and [`62dc7eb0`](https://gitlab.com/OpenMW/openmw/-/commit/62dc7eb099805f8d4021ff20b37bf3ee998ad895) |
| Staggered shadow cascades (`4c2ccc8253`; setting in `22e7beaf5f`) | Both shadow maps rendered on the same frame, so every second frame was 2–3 ms slower. | Walking: frames over 18 ms 2.8% to 0.6%, p99 18.7 to 17.7 ms (P1, SC1). | [Unreal Engine directional lights](https://dev.epicgames.com/documentation/unreal-engine/directional-lights-in-unreal-engine) |
| SD card stalls: the log, door destinations and animation files (`0ac801b16b`) | The log was flushed to the SD card after each line; the local map's door markers loaded each destination cell's objects to read its name; animation files were read twice for a hash nothing uses. | Walking: cell changes 156 to 107–113 ms; the 60 ms door-marker frames and the 83 ms camera-switch frame gone; main menu 9.3 to 8.1 s after start (MG1, FX1). | — |

The main thread now sets the frame rate, with culling, particles, CPU skinning and the crosshair
raycast as its largest costs.

## Install

1. Download `openmw-nx2-<version>.zip` from the
   [latest release](https://github.com/andrewoconnor/openmw-nx2/releases/latest), and extract it. The
   release's `.elf.zst` file isn't needed for playing.
2. Copy its `switch` folder to the root of the SD card.
3. Copy everything in Morrowind's `Data Files` folder into `switch/openmw/data` on the card, and
   `Morrowind.ini` into `switch/openmw`. The card then has `switch/openmw/data/Morrowind.esm` and
   `switch/openmw/Morrowind.ini`.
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

It writes `nx2bench: start` and `nx2bench: end` to the log. The controls stay idle, so after 30 s
the game switches to its vanity camera, behind the player, for the rest of the run.

To run it:
1. Copy the contents of `bench/data` to `sdmc:/switch/openmw/data/`.
2. Add `content=nx2bench.omwscripts` to the end of `sdmc:/switch/openmw/config/openmw.cfg`.
3. Set `OPENMW_OSG_STATS_FILE` and `OPENMW_OSG_STATS_LIST` in `sdmc:/switch/openmw/environment.txt`.
   See `openmw/switch/README.md`, and leave out `gpu`.
4. Load a save, and leave the controls alone until the game quits.
5. Copy `openmw.log` and `osg_stats.txt` to a folder, then run `scripts/analyze-run.py <folder>...`.

Remove the `content=` line to play normally again.

`scripts/analyze-run.py` also reads runs without the benchmark, such as a walk, from 5 s after loading
to the end. It prints frame times for even and odd frames, the sound preload line, and the startup
time. With `OPENMW_TERRAIN_TRACE` set, `scripts/analyze-terrain-trace.py` reads the terrain trace.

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
