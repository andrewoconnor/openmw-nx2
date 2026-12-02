# Handoff

The current state of the Switch 2 port, for the next person or agent to pick up. `README.md`
covers building and installing. `openmw/switch/README.md` covers the port itself.

## State

- **Engine:** OpenMW 0.51.0 with OpenSceneGraph, through Zink on OunceVK (Mesa NVK). It renders with
  desktop OpenGL 4.6.
- **Engine source:** fork `andrewoconnor/openmw-nx`, branch `switch2`, in the `openmw/` submodule.
  It's Switch 2 only.
- **Tested on hardware:** new game, tutorial, saving and loading, Seyda Neen and Vivec, handheld.
- **Performance:** a Vivec waterfront benchmark at native 1920x1080 runs at about 76 fps (64–91).
  That's with view distance 7168, distant terrain, water reflections of buildings and no refraction,
  at 120 Hz with VRR.
- **This repo:** branch `toolchain`.
- **Release zip:** `scripts/package.sh` builds it. It holds `switch/openmw`, `INSTALL.txt`, the
  license texts and `SOURCE.txt`.
- **Installing:** copy `switch` to the card, copy the Morrowind folder into `switch/openmw`, and
  start OpenMW.

## What moved the needle

1. **120 Hz with VRR** (`nwindowSetFrameRates(0, 60, true)`, the default): frame rates rose above 60
   and stayed smooth.
2. **Refraction off:** at 1080p in handheld mode, the GPU (561 MHz) is the limit, and refraction cost
   3.7 ms a frame. Turning it off took the benchmark from 62 to 76 fps. The user accepts the water
   without it.
3. **`-O3`:** the main and draw threads got 8–14% faster. It gains little while the GPU is the limit.
4. **`camera y multiplier = 0.66`:** this made the stick camera feel right. It's not a performance
   change.

## Where the time goes now

At native 1080p in handheld mode with refraction off:
- the main thread (culling about 6 ms) and the GPU are close to each other;
- with refraction on, the GPU is clearly the limit;
- at 720p, the main thread is the limit at about 74 fps.

The user won't accept anything below native resolution.

## Platform facts

- **Cores:** the game gets 6 (mask 0x3f). The main thread is locked to core 0.
- **Thread priorities:** libounce starts pthreads at priority 0x3B, the lowest.
  `setCurrentThreadPriority` raises the named threads.
- **Clocks, handheld:** CPU 1100.8 MHz, GPU 561 MHz, memory 2133 MHz. FastLoad boost raises the CPU
  clock but throttles the GPU.
- **Present modes:** OunceVK has FIFO and MAILBOX only, so the screen never tears.
- **Never use OSG's `gpu` stats** (in `OPENMW_OSG_STATS_LIST=times`): the timers stall Zink and make
  frames uneven.
- **The navmesh builder** runs a core flat out for minutes after a load. The disk cache is off,
  because SQLite on SD is slow.
- **Crash handling:** exception handlers never run under kaiHEN. Only `abort()` writes
  `config/crash.log`.
- **OunceShell** uses OunceVK too. If `sdmc:/config/ouncevk/profile-log.txt` exists, it overwrites
  and locks `profile.log`.
- **FTP copies** of large files, such as `profile.bin`, are sometimes cut short. Compare the sizes.

## Measuring

- **Benchmark:** `bench/data` (`nx2bench`), described in `README.md`. Summarize runs with
  `scripts/analyze-run.py`. Differences under about 2 fps are noise. Hand-walked runs vary by ±3–6 fps.
- **Profiles:** in the container, with `PATH=$DEVKITPRO/devkitA64/bin:$PATH`, run:

      python3 openmw/switch/profile.py profile.bin openmw.elf --thread <name> --from <s> --to <s>

  Profile time 0 is about the first log line. `OPENMW_SWITCH_PROFILE_THREADS=all` adds Mesa's
  threads: Zink's threaded-context thread waits in `kopper_acquire`, and its present thread waits in
  `vk_common_WaitForFences` when the GPU is the limit.
- **Saved ELFs:** the ELF matching each NRO that ran on the console is in `build/profiles/`, named
  `openmw-<first 7 of the NRO's SHA-256>.elf`. CI uploads `openmw-nx2-<version>.elf.zst` with each build, and attaches it to each release.
- **Revision line:** the log shows the revision that CMake recorded at configure time. Commit the
  fork before building.

## The user's console

- **Layout:** `sdmc:/switch/openmw` holds the build. The game data is in `data/`, with
  `Morrowind.ini` next to it; that layout still works. The benchmark mod is in `data/`, and
  `config/openmw.cfg` ends with `content=nx2bench.omwscripts`.
- **Water save:** "Day 1 - 16 Last Seed 2 p.m." at a Vivec waterfront.
- **`settings.cfg`:** view distance 7168, distant terrain, water shader, reflection detail 2,
  refraction off, camera y multiplier 0.66.
- **`environment.txt`:** stats file and list (without `gpu`), profile, `OPENMW_SWITCH_FRAME_RATES=0,60,1`,
  and `OPENMW_SWITCH_PROFILE_THREADS=all`. It may also hold two old lines that no longer do
  anything; remove them.
- **Testing:** the user is patient with hardware tests. Give exact file lists and steps, and keep each
  run to one change.

## Next steps

1. **Push:** push `toolchain`, check that CI passes, and open a draft PR to `master`.
2. **More headroom (optional):** benchmark `distant terrain = false` and `anisotropy = 0` with
   refraction off.
3. **OpenMW 0.52.0-rc1:** upstream tag `openmw-52-rc1`. Rebase the fork's Switch commits onto it, in a
   new branch. It brings a newer OSGoS. Master's OSGoS (`e568aac`) also draws particles as triangles,
   which costs Zink less.
4. **LSFG:** the user owns `Lossless.dll`, and Eden-nx2 has an implementation. It would need a hook in
   OunceVK's swapchain, and it costs GPU time.
5. **Docked:** measure at 1080p docked, where the GPU clock is higher.

## Working notes

- Follow `~/.pi/agent/AGENTS.md`: no code comments; PR descriptions of at most 3 bullets; draft PRs;
  scratch files under `.git/scratch/`.
- Reference clones are in `.git/scratch/`: OunceVK, libounce, kaiHEN, ounce-hbloader, OunceShell,
  Dolphin-nx2, Eden-nx2, Seamus's port, upstream OpenMW and OSGoS.
