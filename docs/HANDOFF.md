# Handoff

The current state of the Switch 2 port, for the next person or agent to pick up. `README.md`
covers building and installing. `openmw/switch/README.md` covers the port itself.
`docs/OPTIMIZATION-HANDOFF.md` covers the optimization cycle of 1–3 December 2026.

## State

- **Engine:** OpenMW 0.51.0 with OpenSceneGraph, through Zink on OunceVK (Mesa NVK). It renders with
  desktop OpenGL 4.6.
- **Engine source:** fork `andrewoconnor/openmw-nx`, branch `switch2`, in the `openmw/` submodule.
  It's Switch 2 only.
- **OunceVK:** built from source with `scripts/build-ouncevk.sh`, from release 20261123.1 plus the
  patches in `patches/ouncevk`.
- **Tested on hardware:** new game, tutorial, saving and loading, Seyda Neen and Vivec, handheld.
- **Performance:** the Vivec waterfront benchmark at native 1920x1080 runs at 76 fps with shadows
  (2 maps, 2048, `shadow update interval = 2`), MSAA 2x and alpha-to-coverage. That's with view
  distance 7168, distant terrain, water reflections of buildings, no refraction and a `navmesh.db`
  made on a PC, at 120 Hz with VRR. Without shadows and MSAA it ran at 79 fps before the compression
  fix.
- **This repo:** branch `toolchain`.
- **Release zip:** `scripts/package.sh` builds it. It holds `switch/openmw`, `INSTALL.txt`, the
  license texts and `SOURCE.txt`.
- **Installing:** copy `switch` to the card, copy the Morrowind folder into `switch/openmw`, and
  start OpenMW.

## What moved the needle

1. **120 Hz with VRR** (`nwindowSetFrameRates(0, 60, true)`, the default): frame rates rose above 60
   and stayed smooth.
2. **Refraction off:** refraction cost 3.7 ms a frame on the GPU. Turning it off took the benchmark
   from 62 to 76 fps. The user accepts the water without it.
3. **`-O3`:** the main and draw threads got 8–14% faster.
4. **Colour render target compression** (`patches/ouncevk/0004`): NVK reported optimal device access
   for host image copies, so Zink asked for them on every colour render target, and NVK turns
   compression off for those. With shadows on, the benchmark went from 63 to 70 fps, and the GPU
   stopped being the limit (run C1).
5. **Shadow map reuse** (`shadow update interval = 2`, two cherry-picked commits by kartoffels123,
   plus fixes in `0641182166`): shadow maps are culled and drawn every second frame and shared
   between the two cull buffers. With shadows on, 70 to 80 fps (runs SR2 and SR3).
6. **GPU-marker polls** (`patches/ouncevk/0001`): Zink checks whether the GPU still uses a buffer
   before each update. Each check was a GPU-service request. It saved the draw thread 1.7 ms a frame
   (run J). It did not raise fps while the GPU was the limit.
7. **`navmesh.db` made on a PC, read-only:** loads 1.8 s faster (run K2). 585 of 709 tiles came from
   the file.
8. **Navmesh move scheduling:** Vivec's turning banners kept the navmesh thread at 100% of a core.
   `min update interval ms = 5000` first took it to 6% (run L). The fork's move scheduling replaced
   that override, at 25% with OpenMW's 250 ms (run Q1).
9. **`camera y multiplier = 0.66`:** this made the stick camera feel right. It's not a performance
   change.

## Where the time goes now

With the settings in **Performance**, the main thread and the GPU take about the same time per frame
(run AA2). The main thread spends it on culling (the main view, the reflection camera and the shadow
maps), particles (2.3 ms) and the crosshair focus raycast (1 ms). MSAA 4x makes the GPU the limit at
67 fps (run AA4). The user won't accept anything below native resolution.

## Platform facts

- **Cores:** the game gets 6 (mask 0x3f). The main thread is locked to core 0.
- **Thread priorities:** libounce starts pthreads at priority 0x3B, the lowest.
  `setCurrentThreadPriority` raises the named threads.
- **Clocks, handheld:** CPU 1100.8 MHz, GPU 561 MHz, memory 2133 MHz. FastLoad boost raises the CPU
  clock but throttles the GPU.
- **Present modes:** OunceVK has FIFO and MAILBOX only, so the screen never tears.
- **Never use OSG's `gpu` stats** (in `OPENMW_OSG_STATS_LIST=times`): the timers stall Zink and make
  frames uneven.
- **No file locks:** libnx's `fcntl` returns 95 for `F_SETLK` without setting `errno`, so SQLite
  fails every read with a disk I/O error unless the file is opened `immutable=1`.
- **No multisampled EGL windows:** asking SDL for one fails to create the window surface. MSAA works
  through the post-processor's framebuffer.
- **Crash handling:** exception handlers never run under kaiHEN. Only `abort()` writes
  `config/crash.log`.
- **OunceShell** uses OunceVK too. If `sdmc:/config/ouncevk/profile-log.txt` exists, it overwrites
  and locks `profile.log`, so OpenMW's driver profile log can't be copied off. Use the "GPU memory"
  line in `openmw.log` instead.
- **FTP copies** of large files, such as `profile.bin`, are sometimes cut short. Compare the sizes.
  `.git/scratch/analysis/profile_partial.py` reads a cut file.

## Measuring

- **Benchmark:** `bench/data` (`nx2bench`), described in `README.md`. Summarize runs with
  `scripts/analyze-run.py`. Differences under about 2 fps are noise. Hand-walked runs vary by ±3–6 fps.
  Runs are in `build/runs/`.
- **Profiles:** in the container, with `PATH=$DEVKITPRO/devkitA64/bin:$PATH`, run:

      python3 openmw/switch/profile.py profile.bin openmw.elf --thread <name> --from <s> --to <s>

  Profile time 0 is about the first log line. `OPENMW_SWITCH_PROFILE_THREADS=all` adds Mesa's
  threads. When the GPU is the limit, Zink's threaded-context thread waits in `kopper_acquire`, and
  the present thread waits in `vk_common_WaitForFences`.
- **Navmesh counters:** add `resource` to `OPENMW_OSG_STATS_LIST` to get `NavMesh DbCache Get/Hit`
  and the job counts in `osg_stats.txt`.
- **Saved ELFs:** the ELF matching each NRO that ran on the console is in `build/profiles/`, named
  `openmw-<first 7 of the NRO's SHA-256>.elf`. CI uploads `openmw-nx2-<version>.elf.zst` with each build, and attaches it to each release.
- **Revision line:** the log shows the revision that CMake recorded at configure time. Commit the
  fork before building.
- **Copying a build:** a new setting changes `defaults.bin`, and the game stops at startup with an
  old one. List every changed file in `sdcard/switch/openmw`, not only `openmw.nro`.

## The user's console

- **Layout:** `sdmc:/switch/openmw` holds the build. The game data is in `data/`, with
  `Morrowind.ini` next to it; that layout still works. The benchmark mod is in `data/`, and
  `config/openmw.cfg` ends with `content=nx2bench.omwscripts`. `navmesh.db`, made on the user's PC,
  is in `switch/openmw`.
- **Water save:** "Day 1 - 16 Last Seed 2 p.m." at a Vivec waterfront.
- **`settings.cfg`:** the settings in **Performance**, plus reflection detail 2, water small feature
  culling pixel size 40, maximum light distance 4096, camera y multiplier 0.66,
  `min update interval ms = 250` and `moving object max commit interval ms = 1000`. The last two
  equal the defaults.
- **`environment.txt`:** stats file and list (`event;frame_rate;update;engine;rendering;resource`),
  profile, `OPENMW_SWITCH_FRAME_RATES=0,60,1` and `OPENMW_SWITCH_PROFILE_THREADS=all`.
- **Testing:** the user is patient with hardware tests, but prefers few runs. Give exact file lists
  and steps.

## Next steps

`docs/OPTIMIZATION-HANDOFF.md` has the detailed state and next steps of the optimization work.

1. **Review:** the draft PR to `master` (#2) is open.
2. **Benchmark the new defaults:** run `nx2bench` with `view reuse distance = 512`,
   `preload sound effects = true` and `stagger shadow map updates = true`, which this build sets by
   default, and update the README's Performance table.
3. **Main thread:** run the focus raycast every second frame (about 0.5 ms), and turn on small feature
   culling for the shadow cameras (`mwshadowtechnique.cpp:588`). The local map's door markers load
   destination cells on the main thread (55–70 ms spikes), and the first switch to third person
   loads the player's animations (80 ms).
4. **Upstream:** offer `patches/ouncevk/0001` and `0004` to OunceVK, and `0004` to Mesa.
5. **OpenMW 0.52.0-rc1:** upstream tag `openmw-52-rc1`. Rebase the fork's Switch commits onto it, in a
   new branch. It brings a newer OSGoS. Master's OSGoS (`e568aac`) also draws particles as triangles,
   which costs Zink less.
6. **Docked:** measure at 1080p docked, where the GPU clock is higher.

## Working notes

- Follow `~/.pi/agent/AGENTS.md`: no code comments; PR descriptions of at most 3 bullets; draft PRs;
  scratch files under `.git/scratch/`.
- Reference clones are in `.git/scratch/`: OunceVK (branch `nx2-local` holds the patch series),
  libounce, kaiHEN, ounce-hbloader, OunceShell, Dolphin-nx2, Eden-nx2, Seamus's port, upstream
  OpenMW and OSGoS.
