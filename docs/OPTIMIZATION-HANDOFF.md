# Optimization handoff, 1–3 December 2026

What this optimization cycle measured, changed and left open. `docs/HANDOFF.md` covers the port in
general. This file covers the cycle that took the Vivec benchmark from 76 fps without shadows or
antialiasing to 76 fps with both.

## Where things stand

- **This repo:** branch `toolchain`. It builds OunceVK from source with the patches in
  `patches/ouncevk`, and its `README.md` lists the base settings and each optimization.
- **Fork:** `andrewoconnor/openmw-nx`, branch `switch2`, at `dad837fed5`. This repo's submodule
  pointer is updated to it. `011376690e` and `215f3946be` fix review findings: a crash on a collision
  shape without an instance, and stationary commits lost to the AABB filter (see "Navmesh rebuilds
  from moving objects"). `a71893647f` drops the `min update interval ms = 5000` override, so OpenMW's
  250 ms applies. `9e509b9ac7` trims the sound preload to its load loop and one log line.
  `22e7beaf5f` turns the three environment variables into settings: `[Terrain] view reuse distance`,
  `[Sound] preload sound effects` and `[Shadows] stagger shadow map updates`. Their defaults keep
  OpenMW's behaviour, and `defaults.bin` sets 512, true and true. `8ae90e1be8` asks for a
  single-sampled window with one guard that sets the window's antialiasing to 0, in place of three.
  `dad837fed5` defaults `moving object max commit interval ms` to 1000, the value every run since Q1
  used, in place of 2000, which was never measured. It stays a setting.
- **Pushed:** neither repo since `dfa207e48e` (fork) and `f089247` (this repo). CI needs the fork
  pushed before this repo, because it checks out the submodule commit.
- **On the console:** NRO `afc1356` (fork `8ae90e1be8`), run as MG1 (see Run MG1). The current
  build, NRO `0f943fa` (fork `dad837fed5`), differs in `defaults.bin` and the revision line only,
  and has not been run. The benchmark has not been run with the three new settings on. The ELFs are
  in `build/profiles/`.

## Benchmark

`bench/data` (`nx2bench`) loads the save "Day 1 - 16 Last Seed 2 p.m." at a Vivec waterfront, waits
10 s and turns the player twice in 60 s. All runs are handheld, 1920x1080, 120 Hz with VRR, CPU
1100.8 MHz, GPU 561 MHz. Runs are in `build/runs/`, and the ELF of each NRO is in
`build/profiles/openmw-<first 7 of the NRO's SHA-256>.elf`.

The fps of the same build varies by about 3 between sessions; K2 against L showed it. Differences
under 3 fps need repeated runs.

| Run | Change from the run before | fps | Notes |
|---|---|---|---|
| H | Refraction off (before this cycle) | 75.9 | GPU the limit |
| J | OunceVK: GPU-marker checks | 76.3 | Draw thread in IPC: 13.9% to 1.1% |
| K | `navmesh.db` from a PC | 74.8 | Not read: write guard and missing file locks |
| K2 | `navmesh.db` opened read-only and immutable | 79.6 | Load 4.8 s to 3.0 s |
| K3 | `resource` in the stats list | 79.2 | 585 of 709 tiles from the file; 26 rebuilds/s |
| L | `min update interval ms = 5000` | 76.2 | 1.6 rebuilds/s; navmesh worker 100% to 6% |
| S1 | Shadows on | 63.1 | Shadow culls +3 ms on the main thread |
| C1 | OunceVK: compressed colour render targets | 69.6 | GPU stops being the limit |
| SR2 | `shadow update interval = 2` | 79.6 | Character shadows wobble |
| SR3 | Valid-region fix and shared shadow maps | 79.5 | Shadows at most 1 frame old |
| AA4 | MSAA 4x, alpha-to-coverage, 2048 shadow maps | 67.1 | GPU the limit again |
| AA2 | MSAA 2x instead of 4x | 76.0 | Final settings |
| P | Per-tile navmesh change reports, 250 ms | 73.6 | 24.7 rebuilds/s, 60% change their tile |
| Q1 | Committed snapshots and move scheduling, 1000 ms | 75.0 | 6.8 rebuilds/s; navmesh worker 92% to 25% |
| T1 | Stats buffer; camera preload `nearest`, takeover on | 76.9 | p99.9 55.4 to 38.2 ms; terrain hitch unchanged |
| R1 | Reuse distance 512 instead of camera preload and takeover | 75.8 | p99.9 27.5 ms; no frames over 34 ms; no terrain hitch |
| W1 | R1's build and settings, walking along the Vivec canals (not the benchmark) | 67.0 | 18 view rebuilds, 10 ms of chunk builds in culling |
| W2 | MyGUI `GL_STREAM_DRAW` and CPU blendmap mipmaps; walking, one cell change | 69.2 | p99 27.3 to 18.5 ms; GPU waits from MyGUI and blendmaps gone |
| W3 | Upstream `690395d9` and `6c985d47`; walking, one cell change | 66.9 | Probing per sound load 15 to 8 ms; now during the first reads |
| P1 | Sound preload on; walking, one cell change | 67.7 | No sounds loaded during play; startup 5.8 s longer; 4 frames over 34 ms |
| SC1 | Staggered shadow cascades; walking, one cell change | 67.1 | Frames over 18 ms 2.8% to 0.6%; p99 18.7 to 17.7 ms |
| PR1 | WAV stream probe ends after the first packet; walking | 68.2 | Sound preload 5.83 to 2.08 s; startup 17.1 to 14.7 s |
| SF1 | Stationary commit fix; walking, two cell changes | 69.5 | No stationary commits; navmesh worker 36% |
| MG1 | Settings in place of environment variables, trimmed preload, one MSAA guard; walking | 69.0 | p99 16.89 ms; 0.4% over 18 ms; MSAA on |

## Final settings

These are the user's settings. They match the fork's Switch defaults:

    [Video]       antialiasing = 2
    [Water]       shader = true, refraction = false, reflection detail = 2, rtt size = 512,
                  small feature culling pixel size = 40
    [Camera]      viewing distance = 7168
    [Terrain]     distant terrain = true
    [Shaders]     maximum light distance = 4096, antialias alpha test = true
    [Shadows]     enable shadows = true; actor, player and object shadows on; terrain shadows off;
                  number of shadow maps = 2, maximum shadow map distance = 4096,
                  shadow map resolution = 2048, shadow update interval = 2
    [Navigator]   enable nav mesh disk cache = true, write to navmeshdb = false,
                  min update interval ms = 250, moving object max commit interval ms = 1000
    [Input]       camera y multiplier = 0.66

## Findings and changes

### OunceVK GPU-marker checks (`patches/ouncevk/0001`)

Zink asks whether the GPU still uses a buffer before each update (`zink_context_is_resource_busy`,
timeout 0). OunceVK answered every check with a GSV counter read, an IPC request, about 1.8 ms a
frame on the draw thread. Each batch already ends with a semaphore release that writes a marker to
CPU-uncached memory, so a check without wait now reads the marker first and returns "pending" without
a request. Completion still needs the counter, the marker and channel health. No fps change while the
GPU was the limit.

### OunceVK compressed colour render targets (`patches/ouncevk/0004`)

NVK turns compression off for images with `VK_IMAGE_USAGE_HOST_TRANSFER_BIT`, but always reported
`optimalDeviceAccess = true`. Zink keeps host transfer when the driver reports optimal access, so it
added it to every colour render target, and none were compressed. Depth formats have no host transfer
in NVK, so they were compressed. NVK now reports neither optimal access nor an identical layout for
images that could otherwise be compressed, and Zink drops host transfer for them. With shadows on,
63 to 70 fps. The log line "GPU memory: N compressed allocations" (patches 0002 and 0003, fork commit
`2ea61cc1b5`) counts them: 23 without MSAA, 33 with 2x. This bug is likely in desktop NVK and Mesa too.

### navmesh.db read-only (`c5b7eb48eb`)

A `navmesh.db` made on a PC with `openmw-navmeshtool --process-interior-cells` works on the console.
The tile key holds the recast settings, the actor size, water, terrain heights and, for each object,
a shape ID and the position from the ESM, so it doesn't depend on floating-point differences. Two
things stopped it being read:
- the write guard refused SQLite's read-write open of `/switch/openmw/navmesh.db`;
- libnx's `fcntl` returns 95 for `F_SETLK` without setting `errno`, so SQLite failed every read with
  "disk I/O error", even read-only.

With `write to navmeshdb = false`, `Sqlite3::makeImmutableDb` opens the file read-only with
`immutable=1`: no locks, no writes, no journal, and a missing file isn't created. Hit rate at the
waterfront: 83%. Loading 1.8 s faster. One run was 3 fps faster, but later runs with the same file
were not, so there's no confirmed fps gain.

### Navmesh rebuilds from moving objects

Vivec's banners turn on every frame (`OutsideBanner`, through `OpRotate` and
`World::rotateObject`). Each turn marked their tiles changed, and each rebuild costs about 38 ms on
this CPU, so the navmesh worker ran at 92–100% for as long as the player stayed nearby.

- **#4917's mechanism was broken by a global version** (fixed in `78cb52b695`). OpenMW stops
  updating an object whose accumulated bounds stop growing while the navmesh doesn't change. Each
  finished tile reported the version of the whole navmesh, which rises when any tile changes, so any
  change reset every object. Reports now count as a change only when the job changed its own tile,
  with new stats "NavMesh Changed Tiles" and "NavMesh Unchanged Tiles". It didn't stop the banners:
  60% of their rebuilds really change the tile (run P).
- **Builds read live animated geometry** (fixed in `d34efcff72`). `makeMesh` copied the top-level
  transform under the lock but only a reference to the Bullet shape, and the builder read compound
  child transforms and scalings from it outside the lock while `animateCollisionShapes` changed them.
  Each object now keeps an immutable `RecastMeshObjectSnapshot` of its committed geometry: every leaf
  with world transform and scaling, the `ObjectTransform` and the area type. Scaled triangle mesh
  leaves keep the shared unscaled BVH mesh, which the shape instance's source owns; box leaves keep
  half extents. Updates pass the `ObjectTransform`, so the db key matches the committed pose. Tiles
  with an animated shape skip the db.
- **Moves are scheduled** (`3dc0e27a86`). Updates change only the observed pose. The displacement
  from the committed pose is measured per leaf, from the corners of its local bounds under both
  transforms and scalings. New `[Navigator]` settings:
  - `moving object threshold = 7`: moves within it never commit;
  - `moving object time to stationary ms = 500`: commit once still that long;
  - `moving object max commit interval ms = 1000` (2000 until `dad837fed5`): while moving, commit at
    most this often; 0 commits only once the object stops.
  The check runs on every navigator update, so it doesn't need further moves, and small moves add up
  against the committed pose. Add and remove still apply at once. Threshold 0 and time 0 restore the
  old behaviour. New stats: "NavMesh Recast Commits", "... Stationary Commits",
  "... Forced Commits", "... Subthreshold Moves", "... Moving Objects".
- **Result in Q1** (1000 ms interval, 250 ms min update interval): 138 banner moves a second stay
  within the threshold. 1–3 objects go beyond it, never stop, and commit once a second, about 2.6
  tiles each. Rebuilds 24.7/s to 6.8/s, worker 92% to 25%, frame times unchanged.
- **Stationary commits** (`215f3946be`): the cumulative AABB filter used to skip a stationary
  commit whose pose lay inside the bounds swept since the last navmesh change, such as a door
  closing after it opened. The object then left the moving set with its old pose committed, and
  later rebuilds of its tiles used that pose. A stationary commit now always commits the observed
  pose and marks its tiles changed; forced commits keep the filter. "NavMesh Recast Unfiltered
  Stationary Commits" counts the commits the filter would have skipped. Each costs one tile rebuild
  on the navmesh thread, only when an object stops. Two tests in `tilecachedrecastmeshmanager.cpp`
  cover a close after an open and a forced commit inside the bounds; with the old filter the first
  fails. All 37 tests in that file pass in a host build (`.git/scratch/hosttest/navtest.sh`).
- **Rejected:** a deferral only for scripted moves in `World` (too narrow), skipping banners by name
  or script (asset-specific), and a longer `min update interval ms` alone (it also delays doors).

### Shadow map reuse

`shadow update interval = 2` comes from kartoffels123 (`cfd62b2ea3`, `8270b253de`, cherry-picked
from `kartoffels-ci/openmw` branch `topic/shadows`). It culls and draws shadow maps every second
frame. Two problems, fixed in `1b1ee04aba`:
- on skipped frames the valid region matrix kept the old camera view, so pixels picked shadow maps
  with a stale camera. ShadowData now keeps the light view and projection from before the perspective
  adjustment, and the valid region is recomputed from them every frame;
- each of the two cull buffers skipped its own frames, so shadows were 0, 0, 2, 2 frames old. Updates
  are now planned per view, and the buffer that didn't update borrows the newest maps with
  `copyShadowMap`. Ages are now 0, 1, 0, 1.

Frame times alternate by about 2.4 ms between frames with and without the update. Moving characters'
shadows still lag one frame. A next step is to update the near shadow map every frame and the far one
every second frame.

### MSAA (`abc12a2596`)

The Switch's EGL has no multisampled window configurations, so asking SDL for one failed with
"Could not create GLES window surface", and OpenMW's fallback left `SDL_GL_MULTISAMPLEBUFFERS` set at
0 samples. On Switch 2 the window is now single-sampled; the post-processor draws the scene into its
own multisampled framebuffer. 2x looks almost as good as 4x and keeps the frame times of runs without
MSAA. 4x makes the GPU the limit at 67 fps.

### OSG stats buffer (`8da92a262c`)

`Engine::go` collected the stats in an `std::ostringstream` and wrote it to the SD card every 4 MB,
which caused about 5 frames of 35–47 ms per run. A background writer thread would compete with asset
streaming for the SD card, so the stats now go into a 64 MiB buffer allocated at startup, written
once when the game quits. `profile.bin` already works this way. Run Q1 wrote 22 MB, so a 60 s
benchmark fits with room to spare. When the buffer fills, it is written to the file and reused, and
the log says "OSG stats buffer is full"; a run with that line has stats-write hitches. Compiled with
the devkitA64 compiler; not yet run on the console.

### Defaults and settings overrides (`faaebd76bf`)

`SwitchPackage.cmake` overrides can now name a section, as in
`[Water] small feature culling pixel size=40`. A name in more than one section without one stops the
build.

## Where the time goes now (run Q1)

The main thread is the limit: it waits 3% of the time, while the present thread waits on the GPU 28%.

| Main thread | Share |
|---|---|
| Main-view culling | 33% |
| Particles | 17% |
| Update traversal | 8% |
| Focus raycast (`castCameraToViewportRay`) | 7.8% |
| CPU skinning (`RigGeometry`) | 7.7% |
| Shadow-map culling | 7.4% |
| Mechanics | 5.9% |
| `mi_malloc`/`mi_free` | 5.7% |

Frames over 30 ms, 10–14 per run, have three causes:
- `osg_stats.txt` writes, 35–47 ms, about 5 per run (`writeStats` in `Engine::go`, every 4 MB). They
  only happen in benchmark runs, but they dominate p99.9 (55 ms). `8da92a262c` moves the write to
  quit.
- Ambient region sounds, about 28 ms, about 3 per run: `SoundManager::updateRegionSound` loads the
  file with FFmpeg on the main thread (`SoundBufferPool::loadSfx`). Of the 49 samples (2 ms each) in
  `loadSfx` in Q1, 23 wait on the file system (`svcSendSyncRequest`) and about 20 are
  `avformat_open_input` running every demuxer's probe (`dv_probe`, `mjpeg_probe`, `mp3_read_probe`
  and others). 39 come from region sounds, 10 from `playSound3D`.
- Terrain and object-paging chunks built on the main thread during culling, frame 2610 in Q1
  (89.7 ms, 42.3 s). See "Terrain chunk hitch" below.

## Terrain chunk hitch

The profile clock runs 0.27 s ahead of the `osg_stats.txt` reference time; the stats-write stalls
line up at that offset. Frame 2610 is at 42.57–42.66 s in the profile. In that frame, the main view's
cull (`MWShadowTechnique::cullShadowReceivingScene`) calls `QuadTreeWorld::loadRenderingNode`,
which builds 3 terrain chunks and 3 object-paging chunks that are not in the cache (Terrain Chunk
Count 78 to 81, Object Chunk Count 78 to 81, Land Count 9 to 19). Main-thread samples, 2 ms each:

| Work | Samples |
|---|---|
| Object chunks: `SceneUtil::Optimizer` (flatten transforms, merge geometry) | 10 |
| Object chunks: NIF and DDS loads from the BSA | 6 |
| Object chunks: other, and `CellRef`s read again from the ESM | 5 |
| Terrain chunks: `Land` records read again from the ESM, reopening the file | 7 |
| Terrain chunks: vertex buffers | 2 |
| An NPC's body-part NIFs (`NpcAnimation::updateParts`), unrelated to terrain | 6 |

The other 20 of the frame's 56 samples are the usual frame work and waits.

The next frame (35.5 ms) waits on the draw thread, which renders one new composite map (8 samples).

The cause is the vanity camera. The benchmark gives no input, so after `fVanityDelay` (30 s) of
idle time, `camera.lua` switches from first person to `MODE.Vanity`, which places the camera behind
the player and turns it 3° a second (`updateVanity`). That is 30 s after loading ends: 12.7 + 30 s
in Q1 and 15.7 + 30 s in T1, where the hitch moved to 45.3 s. In the T1 profile,
`calculateFirstPersonPosition` runs until 43.9 s; from 45 s on, the third-person path of
`Camera::updatePosition` and the Lua call to `Camera::setYaw` that only vanity mode makes take
over. So about the last 37 s of each 60 s measurement are in vanity mode, in every run so far.

The switch moves the camera about 200 units in one frame, from the head to behind the player.
`ViewDataMap::getViewData` reuses a camera's view only while the camera is within 150 units of the
point the view was built from, so the main view is rebuilt with LOD chosen from the new position.
The `CellPreloader` preloads terrain only from the player's predicted position. Where a node's LOD
differs between the two positions, the chunk is not in the cache, and the cull builds it. Later
rebuilds, every 15.3 s, find most chunks cached (one more chunk built at 57.7 s in Q1 and 60.7 s in
T1).

Upstream `b2dc25ae` ("Preload terrain for a camera away from the player", with `2c8dfb87`) adds
the camera position, snapped to a 128-unit grid, as a second preload position. It does this only for
`Camera::Mode::Static`, and only when the camera is at least 128 units from the player.

### Run T1

T1 ran NRO `74eead4` with `OPENMW_TERRAIN_PRELOAD_CAMERA=nearest` and
`OPENMW_TERRAIN_PRELOAD_TAKEOVER=1`. The write guard refused `terrain-trace.csv`; `4b7c54be5f`
allows it (NRO `8afaa5a`).
- **Stats writes:** the five 50–65 ms frames are gone. p99.9 went from 55.4 to 38.2 ms, and frames
  over 34 ms from 0.3% to 0.2%. The other 30–50 ms frames remain.
- **Terrain hitch:** unchanged. The same 3 terrain and 3 object chunks were built at 45.4 s (42
  gets, 39 hits, as in Q1), and the frame took 80 ms.
- **Camera preload:** never ran. No `TerrainPreloadItem` samples after loading, and "Terrain
  Published Views" stayed at 1, the load-time player view. The rule adds the camera only in
  `Mode::ThirdPerson`, and the camera was in first person, then in vanity mode.
- **Takeover:** "Terrain Preloaded View Copies" stayed at 0. The 32 view copies all came from
  other cameras' views.

The camera preload cannot catch the vanity switch by itself either. A request made on the frame of
the jump finishes after the cull that needs it.

### Snapping error

Upstream rounds each camera coordinate down to a multiple of 128. The LOD choice uses only x and y:
leaf bounding boxes span all heights, so `Terrain::distance` has no z part. Rounding down is off by
up to 181 units in x and y (222 with z), which is more than the 150-unit reuse distance of
`ViewDataMap`. Rounding to the nearest point is off by up to 91 (111 with z).

In the current code this error does not decide hits by itself. `createIndependentView` views are
not in `mUsedViews`, so the main camera never takes over a preloaded view. Preloading only fills
the chunk caches, and the main camera's own rebuild point picks its LODs. Any preload point that
differs from that point can pick different nodes near a LOD boundary.

### Preload simulation

`.git/scratch/terrain-sim/sim.py` repeats the LOD selection of `QuadTreeWorld` and
`DefaultLodCallback` (minimum size 1/8 cell, LOD factor 1, view distance 7168 / cos 30°, 3×3 active
grid), the 150-unit reuse, the 128-unit merge in `setTerrainPreloadPositions`, and the 5 s cache
expiry. It runs the benchmark's two turns from 300 random player positions and start angles.
Terrain and object chunks have the same keys here: for nodes of one cell or less, `getVertexLod` is
0, so `lodFlags` is always 0. The model assumes every cell has land, and that a preload finishes a
fixed delay after its request. Results are in `.git/scratch/terrain-sim/results.txt`.

Share of runs with a chunk built during culling, camera 192 units out, preload delay 0 / 0.5 / 2 s:

| Camera preload | Current reuse rules | Main camera may take over a preload view |
|---|---|---|
| None | 87 / 87 / 87% | 87 / 87 / 87% |
| Round down (upstream) | 58 / 61 / 75% | 39 / 55 / 70% |
| Round to nearest | 44 / 55 / 82% | 0 / 1 / 57% |
| Exact position | 80 / 81 / 87% | 0 / 0 / 87% |
| Round down, 1 s ahead | 50 / 55 / 69% | 29 / 32 / 65% |
| Round to nearest, 1 s ahead | 24 / 32 / 71% | 0 / 0 / 15% |

With the camera 100 units out, the upstream rule adds no camera position at all (under 128 units),
and misses stay at 65% of runs. If the main camera may take over a preload view, the player's view
alone covers it: 0%.

What the model says:
- With the current reuse rules, no preload position removes the misses. Rounding to the nearest
  point, aimed 1 s ahead, comes closest.
- If preloaded views could be taken over, rounding to the nearest point removes them, as long as
  the preload finishes within about 0.5 s. Rounding down still misses in 39% of runs, because its
  error can exceed the reuse distance.
- "Exact position" is poor without takeover because the 128-unit merge keeps it from restarting
  until the camera has moved 128 units.

Taking over a preload view would need the `CellPreloader` to hand finished views to
`ViewDataMap`, so the main thread never copies a view the worker is still filling. "Preload view
takeover" below does this.

The reuse test in `getViewData` measures in 3D, while LOD uses only x and y. With the camera 120
units above the player's preload point, the player's view is out of reach for a camera 100 units
out. `.git/scratch/terrain-sim/results3d.txt` reruns the model with height, and with the upstream
rule that adds a camera position only from 128 units:

| Camera 100 units out, 120 up, delay 0 / 0.5 s | Current reuse rules | With takeover |
|---|---|---|
| No camera preload | 65 / 65% | 65 / 65% |
| Round down | 42 / 43% | 41 / 43% |
| Round to nearest | 28 / 30% | 0 / 0% |
| Round to nearest, aimed 1 s ahead | 22 / 24% | 0 / 0% |

With the camera 192 units out and 120 up, nearest rounding with takeover is also at 0% for both
delays, and rounding down at 55–57%. Takeover needs nearest rounding: rounding down can be 222
units off in 3D.

### Lead time

- `TerrainPreloadItem::doWork` preloads its positions in order: the player first, then the camera.
  For a still player, the player's view has no new nodes, so it should be quick; the trace measures
  it.
- While an item runs, `setTerrainPreloadPositions` drops new positions unless the grid changed
  (`2c8dfb87` aborts in that case). The next frame asks again, so a request waits for the running
  item.
- The item shares the work queue with cell preloads and the cache update. `preload num threads` is
  1 by default.

### Terrain preload trace (`c280323e00`)

With `OPENMW_TERRAIN_TRACE` set, the game records these events in a buffer allocated at startup,
and writes it as CSV when it quits:
- `P`: player and camera position, each time either moves 16 units, with the camera mode;
- `D`, `Q`: the first deferred request while an item runs, and each request with its positions;
- `S`, `E`: start and end of each position's preload;
- `V`: each culling view rebuild, with the view point and camera kind (main, reflection, shadow);
- `U`: each node a view gives a new rendering node, with the time each chunk manager took;
- `B`: each chunk build, with its key, duration and whether it ran in a preload.

`scripts/analyze-terrain-trace.py <trace>` sorts each chunk that a culling view uses for the first
time into:
- hit, preloaded, with the time from preload to first use;
- late, preload still building, or preloaded afterwards, with the gap;
- preloaded earlier, gone from the cache;
- wrong position: never preloaded.

It also prints request-to-start and per-position preload times, and the camera distance.

`OPENMW_TERRAIN_PRELOAD_CAMERA=floor` applied the upstream rule to the third-person camera, and
`nearest` did the same with rounding to the nearest point. It was removed in `e801feec6a`.

### Preload view takeover (`587e8a359a`, removed in `e801feec6a`)

Removed with the third-person camera preload below, because the reuse distance (R1) fixed the
hitch and neither ran by default. The rest of this section describes the removed code.

With `OPENMW_TERRAIN_PRELOAD_TAKEOVER=1`, cameras can take over a finished preload view through
the existing reuse path:
- **Publish:** `CellPreloader::publishTerrainPreload` runs on the main thread. It runs once per
  finished item, from `updateCache` or before the next item starts, while the worker is not using
  the views. `QuadTreeWorld::publishPreloadedViews` copies each view into `ViewDataMap`, so the next
  preload can reset its own views. The copies share chunk references, as views of different
  cameras already do.
- **Take over:** `ViewDataMap::getViewData` searches the published copies along with other cameras'
  views, with the same rules: active grid, world revision and the 150-unit reuse distance. It
  takes the nearest match. The camera then keeps that view until it moves 150 units from the
  preload point.
- **Grid:** since `2c8dfb87`, the preload grid comes from the predicted position without the
  scene's 1024-unit hysteresis. Within 1024 units past a cell border, the two grids can differ, and
  the camera builds its own view as before.
- **Stale views:** each item records the view revision when it is created, on the main thread. A
  view is published only if no `rebuildViews` happened since, because object-paging changes remove
  chunks that a running preload may already hold. `rebuildViews` also drops the published copies.
- **Not published:** aborted items, items for an old terrain (`setTerrain` now also drops the
  preload views, whose nodes belong to the old quadtree), and empty views. Clearing the preload
  positions also clears the published copies.

The new stats "Terrain View Copies", "Terrain Preloaded View Copies" and "Terrain Published
Views" count takeovers. The trace adds `T` events for publishing, and `V` events for each copy, with
its source. `apps/components_tests/terrain/testviewdata.cpp` covers takeover, copy independence,
distance, grid, a rebuild during the preload, a rebuild after it, and empty views.

The seven tests pass in a host build against OSG core, built in the container by
`.git/scratch/hosttest/build.sh`, with OpenGL functions stubbed. Removing the published views from
the search fails two of them.

### Reuse distance (`c2793ec6a8`)

`[Terrain] view reuse distance` (an environment variable until `22e7beaf5f`) replaces the 150-unit
`ViewDataMap::mReuseDistance` (1 to 4096). The upstream comment says a large value is safe, because each
camera still culls each node itself. The value is also how far a camera can move before its view
is rebuilt, and how far a published view can be taken over from. `addChunkManager` adds it to the
view distance of chunk managers that have one (groundcover only).

Cost of a larger value in this setup:
- **Terrain mesh:** none. For nodes of one cell or less, `getVertexLod` is 0, so a chunk has the
  same vertex spacing at every node size. A stale view changes how chunks are split, not the mesh.
- **Object paging:** chunks drop small objects by distance from the view point they were built for,
  so that point can be up to the reuse distance away.
- **Far edge:** terrain view distance is 7168 / cos 30° = 8277 because fog is planar. A view built
  512 units behind ends 7765 units ahead. Along directions more than about 23° off the line of
  movement, terrain then ends before fog fully covers it. Check this by walking.

`.git/scratch/terrain-sim/reuse.py` models a still player with the vanity jump and orbit, and
walking or running in a straight line with the 1 s predicted preload (active grid held fixed):

| Case, preload delay 0 / 0.5 s | 150: runs with misses | 512: runs with misses |
|---|---|---|
| Vanity jump and orbit | 90 / 91% | 0 / 0% |
| Walking, 150 units/s | 10 / 83% | 3 / 2% |
| Running, 300 units/s | 23 / 61% | 6 / 16% |

At 512, the jump (about 200 units) and the orbit (up to 384) never rebuild the view. While moving,
rebuilds are 3.5–4 times rarer and land closer to recent preloads. Misses per frame stay at 1–2
chunks. The benchmark only covers the still case, so it can show the hitch gone but not the
walking cost.

### Run R1

R1 ran NRO `6572f4c` with `OPENMW_TERRAIN_REUSE_DISTANCE=512` and the trace
(`build/runs/2026-12-03-bench-water-R1/terrain-trace.csv`, 533 events, none dropped):
- **No view rebuilds while measuring.** At 15.9 s, while loading, an intersection visitor built the
  view, and the main, reflection and both shadow cameras copied it. After that, only the shadow
  cameras copied it again, at 43.9 s. Chunk counts stayed at 78 and 78.
- **Vanity mode:** the camera switched at 46.5 s, to 192 units out horizontally and 230 in 3D.
  That is within 512 of the view point, so nothing was rebuilt.
- **Frame times:** p99.9 went from 38.2 (T1) to 27.5 ms, frames over 34 ms from 0.2% to 0%, and
  frames over 25 ms from 18 to 10. Average fps is within session noise.
- **Remaining spikes:** 46 ms at 43.7 s and 38 ms at 59.7 s are region sounds, `loadSfx` from
  `updateRegionSound`: FFmpeg probing and file reads, as before. The 26–30 ms frames between 27 and
  31 s are spread over culling and waits for the draw thread; they appear in T1 too.
- **During loading:** the intersection visitor built 49 object chunks itself (172 ms) while the
  second load-time preload was still running. This is inside the loading screen, not the benchmark.

The walking check from the reuse-distance section is still to do.

### Run W1: walking

W1 (`build/runs/2026-12-03-walk-W1/`) is about 52 s of walking in St. Delyn, 10,900 units at a
median 277 units/s, mostly in first person, with reuse distance 512. No cells loaded after the
start.
- **Terrain:** the main view was rebuilt 18 times, about every 600 units. Of 1,816 chunk uses, 3
  object chunks were built during culling (10.4 ms in one frame, at 62.5 s); the rest came from the
  preload. Preloads finished a median 682 ms before first use, and at least 18 ms before.
- **Hitches:** 15 frames over 34 ms, the worst 92 ms. Apart from loading, the main thread is
  waiting for the draw thread, and the draw thread waits for a GPU batch to finish
  (`zink_wait_on_batch` from `zink_buffer_map` or `zink_image_map`).

Draw-thread waits for a GPU batch after loading, in 2 ms samples:

| Cause | W1 | R1 |
|---|---|---|
| MyGUI vertex buffer update: `OSGVertexBuffer` via `GLBufferObject::compileBuffer`, `tc_buffer_subdata`, `zink_buffer_map` | 274 | 262 |
| Blendmap mipmaps: `TerrainDrawable::compileGLObjects` or `CompositeMapRenderer::compile`, `glGenerateMipmap`, `_mesa_generate_mipmap` | 176 | 23 |
| Other | 9 | 15 |

- **MyGUI:** `OSGVertexBuffer` rotates between two buffers. While the GPU is the limit, it is
  still using the buffer from two frames ago when the next update maps it. These waits match the
  56–68 ms frames at 18.5, 54.1 and 59.3 s in W1, and R1's 26–30 ms frames between 27 and 31 s.
- **Blendmaps:** blendmap images are `GL_ALPHA` (`esmterrain/storage.cpp`) with OSG's default
  mipmapped filter. `st_generate_mipmap` falls back to `_mesa_generate_mipmap` on the CPU, which
  maps the image and waits for the GPU. The likely reason is that `util_gen_mipmap` needs the format
  to be renderable, and zink's A8 is not. These waits match the 87 ms frame at 18.2 s and the
  31–36 ms frames at 60.2–61.0 s, after the view rebuilt.
- **After loading:** the 92 ms frame at 13.9 s is zink compiling pipelines and the shader cache
  compressing entries, with the draw thread waiting on Mesa locks. The 59 ms frame at 16.3 s
  includes a region sound.

### MyGUI and blendmap fixes (`7282f94814`)

- **MyGUI:** `OSGVertexBuffer::create()` sets `GL_STREAM_DRAW` instead of `GL_DYNAMIC_DRAW`. zink
  lets the threaded context keep a CPU copy of buffers under 4 KiB unless their usage is
  `PIPE_USAGE_STREAM` (`zink_resource.c`, `allow_cpu_storage`). The first partial update of such
  a buffer fills that copy by reading the buffer back (`tc_buffer_map`, "cpu storage GPU -> CPU
  copy"), and on zink the read waits for a GPU copy behind all queued work. OSG's
  `GLBufferObject::compileBuffer` never shrinks a buffer, so MyGUI's updates become partial when
  its vertex count drops. Stream buffers get no CPU copy; a partial update goes through a staging
  upload. This cause is inferred from the code and the stack shapes, because the Mesa build has no
  line tables.
- **Blendmaps:** `ChunkManager::createPasses` calls `Terrain::generateMipmaps` (`mipmaps.cpp`) on
  each blendmap before making its texture. It builds the full chain with a 2×2 box filter and sets
  it with `osg::Image::setMipmapLevels`, so OSG uploads each level and never calls
  `glGenerateMipmap`. The work runs where the chunk is built, usually the preload thread. Mesa was
  already building these mipmaps on the CPU, so the result should look the same. Six tests in
  `apps/components_tests/terrain/testmipmaps.cpp` pass in the host harness, and a broken filter
  fails two of them.

### Run W2

W2 (`build/runs/2026-12-03-walk-W2/`) ran NRO `660fa45` with the same settings as W1, for 84 s
of walking, with one cell change at 82.9 s. The profile runs 0.27 s ahead of the stats.

| From 0.5 s after loading | W1 | W2 |
|---|---|---|
| Length | 52 s | 84 s |
| Median | 14.6 ms | 14.3 ms |
| p99 | 27.3 ms | 18.5 ms |
| p99.9 | 58.7 ms | 53.7 ms |
| Frames over 25 ms | 47 | 18 |
| Frames over 34 ms | 15 | 12 |
| Draw-thread GPU waits, MyGUI | 274 | 0 |
| Draw-thread GPU waits, mipmap generation | 176 | 6 |

The 12 frames over 34 ms:
- **Region sounds:** 6 frames, 37–54 ms (20.5, 30.5, 33.3, 58.4, 78.9 and 91.7 s), `loadSfx` on the
  main thread, with FFmpeg probing and file reads.
- **Cell change:** 129 ms at 82.9 s, `Scene::changeCellGrid`.
- **Camera mode switch:** 80 ms at 75.1 s. The first switch between first and third person runs
  `NpcAnimation::rebuild`, which reads the player's animation files (`KeyframeManager::get`) on the
  main thread.
- **Shader compile:** 75 ms at 91.8 s and 73 ms at 13.3 s, on the draw thread. A program used for
  the first time is compiled and linked (`PerContextProgram::linkProgram`); at 13.3 s it is the
  ripples program (`RipplesSurface`).
- **The rest:** one 54 ms frame right after a region sound (30.56 s), and one 37 ms frame after
  loading (14.1 s).

### Run W3

W3 (`build/runs/2026-12-03-walk-W3/`, profile and stats only) ran NRO `281227e` for 56 s of
walking, with a cell change at 64.3 s. The profile runs 0.27 s ahead of the stats.
- **Sound loads:** in the loads that took 10 ms or more, probing fell from 15 to 8 ms per load
  (W2 against W3), and the open no longer probes. The SD card took 16 ms per load, against 8 in W2;
  with 4 and 5 loads, that difference is within noise.
- **Remaining probing:** it is now inside `FFmpegDecoder::getAVAudioData`, on the first packets.
  For 16-bit PCM, FFmpeg's WAV demuxer sets `request_probe` (`handle_stream_probing` in `wavdec.c`)
  to check whether the samples hide another codec, such as DTS over S/PDIF. `probe_codec` in
  `demux.c` then runs `av_probe_input_format3` over every demuxer each time the probe buffer
  doubles, until it reaches `probesize` (64 KiB after `6c985d47`) or 32 packets. This used to run
  inside `avformat_find_stream_info`, which `690395d9` now skips. There is no public API to turn it
  off.
- **Frames over 34 ms:** 8. These are:
  - sound loads at 17.2 and 17.9 s (35 and 60 ms);
  - `LocalMapBase::updateDoorMarkers` at 34.2 s (55 ms, then 52 ms), which loads a door's
    destination cell (`CellStore::load`) on the main thread to name its marker;
  - the first camera switch at 53.0 s (79 ms);
  - an object-paging chunk built during culling at 50.4 s (36 ms);
  - the cell change at 64.3 s (167 ms);
  - a frame just after loading (73 ms).

### Sound preload (`d64a9f8ab2`)

With `[Sound] preload sound effects = true` (`OPENMW_SOUND_PRELOAD=1` until `22e7beaf5f`),
`SoundManager::preloadSounds` runs in `Engine::prepareEngine` after the content files load, while the
loading screen is up. It is synchronous and adds no threads.
- **Same path as gameplay:** `SoundBufferPool::preload` calls `load(soundId)` for each `ESM::Sound`
  record. `loadSound` decodes the whole file (`readAll`) and uploads it with `alBufferData`, so a
  preloaded record is ready for `playSound(soundId)`. Mod overrides and each record's volume and
  distances come from `insertSound`, as in gameplay.
- **Budget:** the preload stops once the cache reaches `buffer cache min`. The last sound can take it
  slightly past that; the gap up to `buffer cache max` is left for sounds loaded during play.
- **Failures:** `loadSound` catches decode errors, logs them and substitutes silence. Nothing happens
  when audio is disabled.
- **Log:** one line, the cache size in MiB and the seconds taken.
- **Switch defaults:** `buffer cache min = 144` and `buffer cache max = 160`, up from 56 and 64, for
  runs with and without the preload.

Until `9e509b9ac7`, the preload also logged sounds loaded, duplicates, failures, the heap in use and
the five slowest files, and reported per-frame "Sound Buffer" stats and a "Sound buffers:" summary
at shutdown. The runs below used those; they were removed once the preload was measured.

`scripts/analyze-run.py` also reads runs without `nx2bench` marks (from 5 s after loading to the
end), and prints startup time from the first log line to the first cell load and the preload log
lines.

### Run P1: walking with the sound preload

P1 (`build/runs/2026-12-03-walk-P1/`) ran NRO `7a919d3` with `OPENMW_SOUND_PRELOAD=1`: 60 s of
walking from 5 s after loading, with a cell change at 74.1 s.
- **Preload:** all 259 `ESM::Sound` records in 5.8 s, 55.5 MiB by `AL_SIZE`, none over the 144 MiB
  budget. 45 records decoded a file another record had already decoded (5.4 MiB). 2 failed, both
  missing from the data: `sound/fx/jetsons doorbell.wav` and `sound/cr/sggn/sggn magic.wav`; startup
  went on, with silence for those two.
- **Heap:** 477.3 MiB in use before and 520.4 after, so 43 MiB, less than the 55.5 MiB of buffers.
  `heapGetFreeSize` counts only whole free 64 KiB units, so "in use" includes free space inside
  partly used pages, and some of the buffers fit in that space.
- **Startup:** 20.0 s from the first log line to the first cell load, against 11.5 s in W2. The
  preload accounts for 5.8 s of it.
- **Where the preload time goes** (2,850 main-thread samples): WAV stream probing 62%, SD reads 26%,
  OpenAL upload 7%, opening files 5%. That is 22 ms per sound, almost all of it per-file overhead.
- **During play:** no sound was loaded on demand, nothing failed and nothing was evicted.
- **Frame times** (from 5 s after loading): median 14.7 ms, p99 18.7, p99.9 29.8. W3 had p99.9 54.6
  and W2 45.4; different walks, so treat it as a direction, not a measurement.
- **Frames over 34 ms:** 4, against 7 in W3 and 10 in W2, and none are sounds. They are the local map's
  door markers loading a destination cell (67 and 70 ms at 41.1 s), the first camera switch (83 ms
  at 63.0 s) and the cell change (140 ms at 74.1 s).

Fork commit `e704f32e7e` sets `probesize` to 32 right after a WAV opens with the named demuxer.
`probe_codec` in `demux.c` then ends the stream probe on the first packet (4 KiB for 22 kHz mono),
with one pass over the demuxers instead of one each time the buffer doubles up to 64 KiB. On a PC,
with Homebrew's FFmpeg 9.1, opening and reading a 106 KB 16-bit WAV went from 2.63 to 0.12 ms, with
identical output (`.git/scratch/probebench`). 8-bit WAVs and MP3s never had this probe.

PR1 (`build/runs/2026-12-04-walk-PR1/`, NRO `d931ac0`, same switches as SC1) measured it on the
console:
- **Preload:** 5.83 to 2.08 s for the same 259 sounds and 55.5 MiB. Startup, from the first log line
  to the first cell load, 17.1 to 14.7 s.
- **What remains** (1,018 main-thread samples): SD reads 65%, opening files 16%, format checks 11%
  (from 1,777 samples to 112), OpenAL upload 9%. The reads come to about 42 MB/s; each open costs
  about 1.2 ms.
- **Frame times** while walking: median 14.66 ms, p99 17.64, 0.5% over 18 ms, in line with SC1.

Still to run: the same walk without the preload on this build, and the benchmark with and without.

Frame times in P1, 30.5–74 s:
- **Main thread:** busy 96% of the time, waiting for the draw thread 4%; the CPU on the main thread
  sets the frame rate. The split is close to the standing benchmark (Q1): main-view culling 24%,
  particles 16%, CPU skinning 8%, terrain and object paging 7%, focus raycast 7%, mechanics 6.5%,
  reflection culling 6%, update traversal 4%, Lua 3.5%, mwscript 2.5%. The profiler keeps at most 32
  frames per stack, so deep cull stacks lose their root, and shadow-map culling is counted under
  main-view culling here.
- **Draw thread:** busy 76%; buffer uploads (`GLBufferObject::compileBuffer`) take 15% of that.
- **Frames over 18 ms:** 81 (2.5%), and 71 of them are 18–20 ms. 68 of those 71 are even-numbered
  frames, the frames that cull and draw shadow maps with `shadow update interval = 2`. Most fall
  between 35 and 40 s, where even frames have a median of 17.0 ms against 14.5 for odd frames: cull
  +3.2 ms and draw +3.5 ms. Between 55 and 70 s the difference is 0.9 ms.
- **Frames over 34 ms:** the 4 listed above.

### Staggered shadow cascades (`4c2ccc8253`)

With `[Shadows] stagger shadow map updates = true` (`OPENMW_SHADOW_STAGGER=1` until `22e7beaf5f`),
`shadow update interval` above 1, more than one shadow map and
one shadow-casting light, each cascade renders on its own frame of the interval: cascade `i`
when `frameNumber % interval == i % interval`. With interval 2 and two maps, the near map renders
on even frames and the far map on odd frames, so each frame culls and draws one map and each map
is at most one frame old, as before. Unreal does the same for mobile cascaded shadows.
- **State:** `MWShadowTechnique::_cascadeUpdates` keeps, per camera and cascade, the `ShadowData`
  last rendered, its view data, frame and time. Each `ViewDependentData` keeps its own `ShadowData`
  per cascade (`_cascadeShadowData`) and a proxy per cascade (`_cascadeProxies`) for borrowing the
  other cull visitor's map, as `copyShadowMap` does for whole lists.
- **A cascade not due this frame:** the view draws with the newest map of that cascade. Its
  `validRegionMatrix` and shadow-space matrix are recomputed for the current eye from the stored
  light view and projection, as on skipped frames today. A cascade renders anyway when it has no
  map yet, its map is `interval` frames or more old, older than 40 ms, or belongs to view data that
  is gone.
- **Every frame:** light selection, the light-space bounds pass (`ComputeLightSpaceBounds`) and the
  split distances run every frame, because the cascade that renders needs them. On skipped frames
  today they don't run, so total CPU work goes up slightly; the gain is in evenness.
- **Seams:** the two maps can come from split distances one frame apart. If the split point moves
  between those frames, a thin band between the cascades could miss shadows for a frame.
- **Measure:** `scripts/analyze-run.py` prints medians and counts over 18 ms for even and odd frames.
  In P1 (whole window): even 15.32 ms median (cull 9.56, draw 11.47, 75 over 18 ms), odd 14.31 ms
  (cull 7.22, draw 9.18, 37 over 18 ms). With the stagger the two should match.

### Run SC1: staggered cascades

SC1 (`build/runs/2026-12-03-walk-SC1/`) ran NRO `6fbe200` with `OPENMW_SHADOW_STAGGER=1` and
`OPENMW_SOUND_PRELOAD=1`: 48.6 s of walking from 5 s after loading, with a cell change at 65.4 s.
The log confirms "Shadow cascades update on alternating frames".

| From 5 s after loading | P1 | SC1 |
|---|---|---|
| Median | 14.73 ms | 14.87 ms |
| p90 | 16.73 ms | 16.14 ms |
| p99 | 18.68 ms | 17.71 ms |
| p99.9 | 29.76 ms | 30.48 ms |
| Frames over 18 ms | 2.8% | 0.6% |
| Frames 16–18 ms | 20% | 12% |
| Even frames, median frame / cull / draw | 15.32 / 9.56 / 11.47 | 14.57 / 8.39 / 9.85 |
| Odd frames, median frame / cull / draw | 14.31 / 7.22 / 9.18 | 15.13 / 9.31 / 11.96 |

- **Same work, spread out:** the even and odd medians add up to 29.6 ms in P1 and 29.7 ms in S1.
  Median cull rose 0.7 ms and draw 1.1 ms, because every frame now does one cascade.
- **The far map costs more:** odd frames, which render the far cascade, are 0.5 ms slower on
  median than even frames. Balancing the split point between the cascades could even this out.
- **Frames over 25 ms:** 7, all outside the shadows: a destination cell loaded on the main thread
  (`ESM::ESMReader` reads, 68 ms at 40.3 s), texture and buffer uploads on the draw thread right
  after (72 ms at 40.4 s), the cell change (117 ms at 65.4 s), and four of 26–30 ms.
- **Not checked yet:** whether a seam between the cascades shows while turning.

### Run MG1: the settings build

MG1 (`build/runs/2026-12-04-walk-MG1/`) ran NRO `afc1356` (fork `8ae90e1be8`) with the new
`defaults.bin` and the user's `settings.cfg`, which sets `min update interval ms = 250` and
`moving object max commit interval ms = 1000`: 68.9 s of walking from 5 s after loading, with one
cell change at 62.8 s.
- **Settings in effect:** the trimmed preload line ("55.4547 MiB in 2.14589 s") only comes from the
  new `defaults.bin`. The log has 36 compressed allocations, as in the other 2x MSAA runs (23
  without MSAA), so the single-guard window still gets MSAA through the post-processor. Even and odd
  frames differ by 0.34 ms on median, as in SF1, so the shadow maps are staggered.
- **Frame times:** 69.0 fps, median 14.51 ms, p99 16.89, p99.9 29.41, 0.4% over 18 ms. Over the
  same 48 s window, PR1 ran at 68.1 fps and SF1 at 69.3, within walk noise.
- **Navmesh:** 2.7 forced commits a second, no stationary commits, worker 33% busy.
- **Spikes:** the cell change (156 ms at 62.8 s, loading and unloading cells), the switch between
  first and third person (83 ms at 58.7 s, `NpcAnimation::setViewMode`), and two GUI updates
  (60 and 57 ms at 35.2 s, `WindowManager::update`).
- **Startup:** `analyze-run.py` reports 19.6 s, but 7.8 s of it is the main menu before the save was
  chosen; the menu appeared after 9.2 s, as in SF1.

## Upstream sound changes

OpenMW master (after 0.51) has a series of sound commits by Thomas Portal that address the
region-sound stall. The fork's base (`6af8cdf622`, April 2026) has none of them:

| Commit | Change | Size |
|---|---|---|
| `690395d9` | Skip `avformat_find_stream_info` when the header fills the codec parameters | +32 −9 |
| `6c985d47` | Name the demuxer from the file extension and cap stream probing | +84 −18 |
| `9ec49cfb` | Head cache: keep the start of recently played files in memory | +692 −7 |
| `62dc7eb0` | Warm queue: fill the head cache on a background thread | +299 −10 |
| `883b12bd` | Build fix for FFmpeg 4 (the Switch build uses 7.1) | +18 −68 |
| `14f15063` | Warm the current cell's region, object and creature sounds | +345 −62 |
| `cf6998aa` | Skip non-audio files when warming music | +10 −1 |
| `7cf7183a` | Skip embedded cover art when opening audio files | +93 −6 |

They add two `[Sound]` settings: `head cache size = 96` (MB, 0 to 4095, 0 turns it off) and
`warm sounds = true`. Buffered sounds such as region sounds read from the head cache but never add to
it, so only the warm queue fills it for them. The warm queue runs one thread at idle priority. It
reads files of up to 1 MiB whole, and only the head (at most 256 KiB) of larger files and voice
lines:
- after content loading, `warmStoreSounds` queues every `ESM::Sound` until the cache is full, and
  the head of every voice line;
- when the player's cell changes, `warmCellSounds` queues the region, object, animation and creature
  sounds of the active cells ahead of the rest.

So with defaults, up to 96 MB is read from the SD card in the background from the main menu on, and
the benchmark load and measurement may overlap with it. `loadSfx` still decodes the whole file on the
main thread; a warmed file only skips the SD card.

`690395d9` and `6c985d47` need no settings and target the probing half of the stall. They are
cherry-picked as `2e256140a8` and `29c9590eed`, with the original author, and applied cleanly.
`guessFormat` names the demuxer for `.wav`, `.mp3`, `.ogg`, `.opus` and `.flac`, and a file that
fails with the named demuxer is opened again with full probing. In W2, probing was 46 of the 91
main-thread samples in `loadSfx`, and waiting for the SD card 35. The head cache
and warm queue target the file-system half, at the cost of those background reads and up to 96 MB
of memory.

## Next steps

1. **Benchmark:** run `nx2bench` with the current build and update the README's Performance table
   and Status line. The user's two `[Navigator]` lines now equal the defaults and can go. Add
   `OPENMW_TERRAIN_TRACE=/switch/openmw/terrain-trace.csv` to that run. Walk and run across open
   terrain with `view reuse distance = 512` and look at the far edge.
2. **Push:** push `switch2` then `toolchain`, and check CI on PR #2. The fork's
   `testpositioncellgrid` case has not been run, because it needs a desktop build.
3. **Tests:** the navmesh changes have two unit tests, for stationary commits, run only in a host
   build (`.git/scratch/hosttest/navtest.sh`). Scenarios still to cover: continuously animated
   geometry, slow movement, moving platforms, rebuilds triggered by an unrelated object in the same
   tile (the committed pose must be used), and object removal. `components_tests` needs a desktop
   build of OpenMW's components.
4. **Hitches:** if loading sounds from the SD card still matters, try the rest of the upstream sound
   series with `warm sounds` on, and compare against the cost of its background reads. For the
   terrain hitch, read a trace first: "late" misses point to lead time.
5. **Main thread:** run the focus raycast every second frame (about 0.5 ms); small feature culling for
   shadow cameras (`mwshadowtechnique.cpp:588`); particles; profile-guided optimization (the Switch 1
   port's PGO flow is in git history, removed in `153c0c6`).
6. **Upstream:** OunceVK patches 0001 and 0004 to `ouncebrew/ouncevk`, 0004 to Mesa; the navmesh
   fixes and the shadow fixes to OpenMW.
7. **Long term:** DetourTileCache obstacles for moving objects, so commits rebuild from stored layers
   instead of raw geometry.

## Working with the console

- **Copy every changed file.** A build with new settings changes `defaults.bin`, and the game stops at
  startup with an old one ("Trying to retrieve a non-existing setting"). Diff
  `build/openmw/sdcard/switch/openmw` against the last build copied and list every file. The NRO goes
  to `sdmc:/switch/openmw/openmw.nro`, not `config/`.
- **Check the build ran:** the log's OpenGL line shows the OunceVK build (for example
  `git-97d70nx3`), and the revision line shows the fork commit configured at build time.
- **FTP copies** of `profile.bin` are sometimes cut short. `.git/scratch/analysis/profile_partial.py`
  reads what arrived.
- **OunceVK's `profile.log`** can't be copied while OunceShell runs if
  `sdmc:/config/ouncevk/profile-log.txt` exists. Use the "GPU memory" line in `openmw.log`.
- **The user prefers few runs.** Combine changes in one run when the profile can separate them.

## Analysis scripts

In `.git/scratch/analysis/`, used with folded profiles from `openmw/switch/profile.py --folded` or
`profile_partial.py --folded`, and `nm -C -n --defined-only` output of the matching ELF:
- `waits.py`, `callers.py`: where a thread waits, and the callers of a function;
- `navstats.py <run> [elf begin end]`: navmesh counters per second from `osg_stats.txt`, worker busy
  time and main-thread navmesh lock waits;
- `navbusy.py`: navmesh worker busy time in 10 s bins;
- `stalls.py`, `hot.py`, `window.py`: long main-thread stretches, bursts of one function, and what
  every thread does around a given time.
