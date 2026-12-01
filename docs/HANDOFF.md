# Handoff: state of the Switch 2 OpenMW port

This file records what has been built, measured and learned so far, for the next person or agent to
pick up. Read `docs/RESEARCH.md` for the original plan and `README.md` for how to build. Dates are
2026-11-30 to 2026-12-01.

## Decision so far

The original plan was to port vsgopenmw, OpenMW's Vulkan fork. Research showed that fork is old and
inactive:

- It's based on upstream as of 2023-10, about 7,160 commits behind.
- Movement is broken, and object paging and normal maps are missing.
- Upstream OpenMW is itself separating its renderer from OSG (`vsg/NNN` merge requests by psi29a).

The port went another way instead: upstream OpenMW 0.51 on OpenSceneGraph and OpenGL, through Zink on
OunceVK (Mesa NVK). It started from Seamus McGrath's Switch 1 port. It runs well: 60–90 fps in Vivec
handheld, depending on settings. Native Vulkan through VSG is not being pursued now.

## Repositories and branches

- **This repo**, `andrewoconnor/openmw-nx2`:
  - Branch `toolchain`, about 25 commits ahead of `master`, not pushed.
  - Branch `ouncevk-glthread`, a marker at the same history.
  - The `toolchain` branch holds:
    - the pinned build container (`Dockerfile`, `packages.lock`) and scripts (`scripts/`);
    - the OunceVK patches (`patches/ouncevk/`);
    - the benchmark mod (`bench/`);
    - the safety checks (`security/`, `scripts/audit-elf.sh`, `scripts/test-*.sh`);
    - CI (`.github/workflows/build.yml`), which has never run.
- **The `openmw/` submodule**, fork `andrewoconnor/openmw-nx`:
  - Branch `switch2`, pushed; HEAD is `6afe3c5`.
  - Branch `switch2-glthread` (`aa210a2`), pushed as a marker.
  - The fork is based on `seamusduncmcgrath/openmw-nx` branch `switch-0.51`, which is OpenMW 0.51.0 plus one port commit.
- **The `extern/ounce-devkit` submodule**, pinned at `707bcc9`. It provides the Vulkan and OpenGL ES examples.

## Build

- **Host:** Podman on an arm64 Mac. The VM was raised to 12 GB memory and 8 CPUs: linking OpenMW
  needs more than 4 GB, and the extra CPUs speed up the Mesa build.
- **Container:** `scripts/container.sh <command>` builds the image and runs the command in it. It first
  runs `scripts/build-ouncevk.sh`. That script builds OunceVK from source at commit `97d7092`, with the
  patches, as package `ouncevk-20261123.1.nx2.2` (about 8 minutes, once). The image installs that
  package in place of the OunceVK release.
- **OpenMW:** `JOBS=6 scripts/container.sh scripts/build-openmw.sh` runs the host tests, the build and
  the ELF audit. Output goes to `build/openmw/` (`openmw.nro`, `openmw.elf`, `sdcard/`).
- **The `-O3` build** was made by hand, in `build/openmw-o3`. I seeded the CMake cache with
  `CMAKE_CXX_FLAGS_RELEASE=-g -O3 -DNDEBUG` and `CMAKE_C_FLAGS_RELEASE=-g -O3 -DNDEBUG`, then ran
  `openmw/switch/build.sh --switch2 build/openmw-o3`. The default build is still `-O2`, the devkitPro
  default. `-O3` is not yet in `build.sh`.
- **Packaging:** zip the contents of `build/<dir>/sdcard/switch/` with `zip -r -X`. The zip holds one
  folder, `openmw/`. Current zips: `build/openmw-switch2.zip` (`-O2`) and `build/openmw-switch2-o3.zip`.
- **Saved ELFs:** every build that ran on the console has its `openmw.elf` saved as
  `build/profiles/openmw-<first 7 of the NRO's SHA-256>.elf`, for symbolizing profiles. They total
  13 GB.
- **Revision line:** the log's "Revision" is recorded when CMake configures. Commit the fork before
  building, or the revision will be wrong.

## Console setup

The console runs kaiHEN. hbmenu opens by starting a native game with R held. Files are copied with
OunceShell's FTP server; leave OunceShell with + and then "Exit OunceShell".

SD card layout:

| Path | Contents |
|---|---|
| `sdmc:/switch/openmw/openmw.nro` | from the zip, with the rest of that folder |
| `sdmc:/switch/openmw/data/` | Morrowind `Data Files`, with Tribunal and Bloodmoon |
| `sdmc:/switch/openmw/Morrowind.ini` | the user's own copy |
| `sdmc:/switch/openmw/config/` | `openmw.cfg` (written on first start), `settings.cfg`, `openmw.log`, input bindings |
| `sdmc:/switch/openmw/saves/` | saves |
| `sdmc:/switch/openmw/environment.txt` | environment variables, read at startup |
| `sdmc:/switch/openmw/data/nx2bench.omwscripts` and `data/scripts/nx2bench/player.lua` | the benchmark mod |

Two files are easy to confuse:
- `openmw/openmw.cfg` ships in the zip and sets `resources=./resources`. Never copy it into `config/`.
  Relative paths resolve from the file's own folder, and the copy broke startup once.
- `config/openmw.cfg` is the user's. The benchmark needs `content=nx2bench.omwscripts` at its end. A
  typo (`nxbench`) caused a fatal error once.

The user's current `environment.txt`:

```
OPENMW_SWITCH_SHOW_STATS=1
OPENMW_OSG_STATS_FILE=/switch/openmw/osg_stats.txt
OPENMW_OSG_STATS_LIST=event;frame_rate;update;engine;rendering
OPENMW_SWITCH_PROFILE=/switch/openmw/profile.bin
OPENMW_SWITCH_FRAME_RATES=0,60,1
mesa_glthread=false
OPENMW_SWITCH_RESERVE_MAIN_CORE=0
OPENMW_SWITCH_PROFILE_THREADS=all
```

The user's current `config/settings.cfg` (Vivec tests):

```
[Water]
shader = true
refraction = true
reflection detail = 2
rtt size = 512
[Input]
camera y multiplier = 0.66
[Camera]
viewing distance = 7168
[Terrain]
distant terrain = true
```

The user may still have `maximum light distance = 4096` and `[Water] small feature culling pixel size
= 40` in `settings.cfg`. Both were tested and should be removed: they gave no gain.

The user won't give up reflections of buildings (`reflection detail = 2`).

## What the port changes (fork `switch2`, over Seamus's `switch-0.51`)

**Switch 2 build:**
- `switch/build.sh --switch2`, using `switch/cmake/Switch2Toolchain.cmake`, which wraps libounce's
  `Switch2.cmake`.
- OpenGL comes from OunceVK's `libEGL.a`. It exports every `gl*` function, so the Switch 1 `glshim/`
  isn't needed.
- The Switch 1 `glthread/` hack isn't built.
- libounce already uses mimalloc 3.5.4 as its allocator, so the port's own `malloc/` copy isn't built.
- The game draws at 1920x1080 in handheld mode too.

**Switch 2 defaults, in `switch/cmake/SwitchPackage.cmake` and `switch.cpp`:**
- The water shader and refraction are on.
- `camera y multiplier = 0.66`. The user confirmed it feels right: the vertical field of view is 60°
  and the horizontal one about 91°, so 60/91 makes both axes cross the screen at the same speed.
- `OPENMW_SWITCH_FRAME_RATES` defaults to `0,60,1`. That calls `nwindowSetFrameRates`: up to 120 Hz
  with VRR on the handheld screen, 60 Hz on a TV. An empty value means a fixed 1/60 s.

**Write guard,** in `switch/compat/nxfsguard.c` and `nxfspolicy.c`:
- libnx's file calls go through the guard via `--wrap`.
- Writes are allowed only in the app folder's `config/`, `saves/`, `screenshots/` and `cache/`, plus
  `profile.bin`, `osg_stats.txt`, `pgo-profile.gcfn` and `/config/ouncevk/profile.log`.
- Matching ignores case, and the guard rejects `..`, `\`, `:`, trailing dots and spaces.
- OunceVK's shader cache is redirected to `cache/` with `MESA_SHADER_CACHE_DIR`.
- Host tests: `switch/tests/nxfspolicy_test.c`, run with AddressSanitizer and UndefinedBehaviorSanitizer by `scripts/test-host.sh`.

**ELF audit,** `scripts/audit-elf.sh`. It fails the build on:
- file system openers other than the SD card's;
- privileged libounce functions (NAND partitions, save data, content, fuses, settings writes, clocks, process memory);
- libounce or libkaihen functions not in `security/platform-api.allow` (update it with `--update-allowlist`);
- file system calls that bypass the guard;
- direct file system or IPC calls from libraries other than those in `security/raw-ipc.allow`.

`scripts/test-audit.sh` checks that the audit rejects programs built to break each rule.

**Diagnostics:**
- The log shows CPU cores, each named thread's cores and priority, the present interval, the clock
  speeds and the glthread state.
- `OPENMW_SWITCH_PROFILE_THREADS=all` samples every thread. The profiler now allows 64 threads.
  Unnamed threads appear as `~N`.
- `OPENMW_SWITCH_RESOLUTION=WxH` overrides the drawing size.
- `OPENMW_SWITCH_TEST_CRASH=1` calls `abort()`.
- `abort()` writes `config/crash.log` (`switch/compat/nxcrash.c`); symbolize it with `scripts/symbolize-crash.sh`.
  Exception handlers never run under kaiHEN: a deliberate crash left no log. kaiHEN probably runs games
  under a debugger. Fatal errors are now logged before the error dialog appears.

**Thread placement,** in `switch/compat/nxcompat.c`: the `pthread_create` wrapper keeps new threads off
the main thread's core (core 0) unless `OPENMW_SWITCH_RESERVE_MAIN_CORE=0`.

## OunceVK patches (`patches/ouncevk/`)

- **`0001`:** OunceVK's `nwindow` EGL driver starts Mesa's glthread when `mesa_glthread=true`. It also
  sets `set_background_context`. Without that, glthread's worker jumps to address 0 at startup: that's a
  real OunceVK bug, worth reporting to ouncebrew.
- **`0002`:** Mesa's queue threads get their creator's priority on Horizon. libounce starts every
  pthread at the lowest priority, 0x3B.

The patches' commit history is in `.git/scratch/ouncebrew_ouncevk`, branch `nx2-patches`.

## Facts about the platform

- **Cores:** 6 for the game (mask 0x3f). The main thread is locked to core 0. pthreads get all six cores at priority 0x3B.
- **Handheld clocks:** CPU 1100.8 MHz, GPU 561 MHz, memory 2133 MHz.
- **FastLoad:** `appletSetCpuBoostMode(FastLoad)` raises the CPU clock but throttles the GPU
  (Eden-nx2's notes say so), so it's only useful during loading.
- **Drivers:** Zink gives desktop OpenGL 4.6 compatibility. OunceVK presents with FIFO and MAILBOX
  only; there is no immediate mode, so the screen never tears.
- **Zink on Horizon** forces the lazy descriptor mode. Every "is this buffer busy" check goes to the GPU
  service (`gsvSyncReadCounter`, an IPC call).
- **VRR works:** with `0,60,1`, the log reports present intervals like 1/78 s.
- **OSG's GPU timers stall Zink.** `OPENMW_OSG_STATS_LIST=times` includes `gpu`, which made frames
  alternate 8/24 ms. Never use `gpu` on Switch 2.
- **The navmesh builder** (`AsyncNavMeshUpdater`) uses a whole core for minutes after a load. The
  Switch 1 port turned the navmesh disk cache off (SQLite on SD is slow).
- **OunceShell** also uses OunceVK. If `sdmc:/config/ouncevk/profile-log.txt` exists, OunceShell's
  driver overwrites and locks `profile.log`, so that log can't be used.
- **Startup** takes about 3.5 s to load, plus the 10 s Bethesda logo video.

## Benchmark

The `bench/data` mod levels the camera, waits 10 s, turns two full circles over 60 s, and quits. It logs
`nx2bench: start` and `end`. `scripts/analyze-run.py build/runs/<run>...` summarizes the 60 s window.
Runs are in `build/runs/`, with `openmw.log`, `osg_stats.txt` and `profile.bin`.

Hand-walked runs vary by ±3–6 fps, so only use the benchmark for A/B tests. Differences under about
2 fps are noise. The water save, "Day 1 - 16 Last Seed 2 p.m.", stands at a Vivec waterfront.

Profiles: run `python3 openmw/switch/profile.py <profile.bin> <matching elf> --from <s> --to <s> --thread <name>`
in the container with `PATH=$DEVKITPRO/devkitA64/bin:$PATH`. Profile time 0 is roughly the first log
line, so the window starts at the `nx2bench: start` time minus the first log line's time, and lasts 60 s.

## Measurements

The settings below are view distance 7168, distant terrain, water shader with refraction and reflection
detail 2, handheld, 120 Hz with VRR.

| Run (water save, benchmark) | fps | Median frame | Culling | Draw traversal |
|---|---|---|---|---|
| A: glthread off, core 0 reserved | 61.6 | 16.3 ms | 7.6 | 8.8 |
| B: glthread on, core 0 reserved | 58.9 | 17.0 ms | 7.1 | 4.8 |
| C: glthread off, not reserved | 61.7 | 16.4 ms | 7.3 | 8.7 |
| C with light distance 4096 and water culling 40 | 61.9 | 16.3 ms | 7.0 | 8.2 |
| C with `-O3` | 62.6 | 16.2 ms | 6.7 | 7.5 |
| D: `-O3`, all threads profiled | 61.9 | 16.3 ms | 6.9 | 8.0 |

Earlier hand-walked results:

| Setup | Result |
|---|---|
| View distance 5081, water and refraction, 60 Hz | 59.5 fps, steady |
| The same at 120 Hz with VRR | about 82 fps (75–95), main thread the limit |
| View distance 7168 with distant terrain | about 61–65 fps |

What these show:
- **glthread** halves OpenSceneGraph's draw work but loses 3 fps. The user felt it was a little
  smoother, and hand-walked runs showed steadier frames with it. The benchmark showed only a small
  steadiness gain. A walking benchmark is still to be built to test it with cell loading.
- **Reserving core 0** changes nothing with glthread off. It helps glthread a little.
- **Settings and `-O3`** cut CPU time by 8–14% but gained at most 1 fps.

**Run D's per-thread profile** shows the limit:
- Zink's threaded-context thread (`~6`) is busy only 25%. It spends 45% of its time in `kopper_acquire`,
  waiting for a swapchain image.
- Zink's present thread (`~2`) spends 76% of its time in `vk_common_WaitForFences`, waiting for the GPU.
- The main thread waits 20% of the time, the draw thread 37%.

So the GPU is most likely the limit at these settings, at 561 MHz in handheld mode. Run E is meant to
confirm it.

## Next steps

1. **Run E:** add `OPENMW_SWITCH_RESOLUTION=1280x720` to run D's environment and run the benchmark on
   the water save. If it is much faster, the GPU is the limit. Then look at:
   1. a render scale plus an FSR 1 style sharpening pass;
   2. a smaller water `rtt size` (384);
   3. docked mode, where the GPU clock is higher;
   4. GPU cost from Zink.

   LSFG frame generation also costs GPU time, so it's a poor fit while the GPU is the limit. The user
   owns `Lossless.dll`. Eden-nx2 has an LSFG implementation, under GPL.
2. **Make `-O3` the default.** Add an option to `switch/build.sh` or set it in the toolchain file.
3. **Decide on the patched OunceVK.** If glthread stays off, go back to the stock release
   (`ouncevk 20261123.1`, SHA-256 `c2ee3f72…`) and keep the patches only on a branch. Report the
   `set_background_context` crash to ouncebrew in either case.
4. **Try OpenMW 0.52.0-rc1.** The user asked for it. Upstream has tag `openmw-52-rc1` (2026-11-01).
   Rebase the fork's Switch commits onto it, in a new branch.
5. **Navmesh:** consider turning the disk cache back on, or limiting the navmesh build. Measure first.
6. **Buffer-busy checks:** a third OunceVK patch could make Zink cache busy results per frame, which
   would save about 10% of the draw thread. Only worthwhile if the CPU becomes the limit again.
7. **Licenses:** the zip contains no license files, so it can't be distributed yet. It needs OpenMW
   GPL-3.0 with a source offer, OSG, SDL, FFmpeg, OpenAL, Mesa (MIT), libounce (ISC) and mimalloc (MIT).
8. **Pushing:** push this repo's `toolchain` branch and open a draft PR. That also gives CI its first run.

## Working notes

- Follow `~/.pi/agent/AGENTS.md`: no code comments; PR descriptions of at most 3 bullets; draft PRs;
  scratch files under `.git/scratch/`.
- Reference clones are in `.git/scratch/`: OunceVK, libounce, kaiHEN, ounce-hbloader, OunceShell,
  Dolphin-nx2, Eden-nx2, PPSSPP-nx2, Seamus's port, vsgopenmw, upstream OpenMW and SDL.
- The user is patient with hardware tests. Give exact file lists and steps, and keep each run small.
