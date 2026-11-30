# Native Vulkan OpenMW Port for Nintendo Switch 2

## Objective

Port OpenMW (Morrowind's open-source engine reimplementation) to Nintendo Switch 2 using the Ounce homebrew development toolkit.

The goal is not simply to get Morrowind running, but to create a performant, maintainable native port that takes advantage of Switch 2 hardware without unnecessary graphics translation layers.

Prioritize native Vulkan rendering, CPU efficiency, modern engine features, mod compatibility, and reproducible builds.

## Primary repositories

### Engine and rendering

- [Upstream OpenMW](https://gitlab.com/OpenMW/openmw)

- [Vulkan-based OpenMW fork](https://github.com/vsgopenmw-dev/vsgopenmw)

- [VulkanSceneGraph](https://github.com/vsg-dev/VulkanSceneGraph)

- [vsgopenmw's custom VSG fork](https://github.com/vsgopenmw-dev/VulkanSceneGraph)

- [VulkanSceneGraph examples](https://github.com/vsg-dev/vsgExamples)

- [SDL/VSG reference implementation](https://github.com/sum1afk/vsgSDL)

### Switch 2 development

- [Ounce devkit](https://github.com/ouncebrew/ounce-devkit)

### Existing ports for reference

- [Modern Switch 1 OpenMW port](https://github.com/seamusduncmcgrath/openmw-nx)

- [Original Switch 1 OpenMW port](https://github.com/fgsfdsfgs/openmw)

- [Original Switch 1 dependency builds](https://github.com/fgsfdsfgs/openmw-switch-deps)

- [PPSSPP Switch 2](https://github.com/XITRIX/ppsspp-nx2)

- [Dolphin Switch 2](https://github.com/MegaCadeDev/dolphin-nx2)

- [Eden Switch 2](https://github.com/davidkalil10/eden-nx2)

- [OpenMW Android](https://github.com/Andiweli/OpenMW-Android)

Verify repository availability, current branches, versions, and dependency requirements before beginning implementation.

## 1. Architectural decision: prioritize native Vulkan

Standard OpenMW uses OpenSceneGraph and OpenGL. Ounce provides OpenGL compatibility through Mesa Zink, which translates OpenGL into Vulkan.

Standard rendering pipeline:

```text
OpenMW
  → OpenSceneGraph
  → OpenGL
  → Zink
  → Vulkan
  → NVK
  → Switch 2 GPU
```

Preferred rendering pipeline:

```text
vsgopenmw
  → VulkanSceneGraph
  → Vulkan
  → NVK
  → Switch 2 GPU
```

OpenMW is notoriously CPU-bound, partially because the original Morrowind assets generate large numbers of draw calls. OpenMW's documentation describes scenes exceeding 8,000 draw calls per frame.

Existing Switch 1 developers have also reported CPU bottlenecks and improvements from occlusion culling, asynchronous physics, and optimized meshes.

Given this, avoiding OpenGL-to-Vulkan translation is an intentional architectural preference. Vulkan also offers more explicit resource management and opportunities for parallel command recording.

However, native Vulkan's performance advantage remains a hypothesis until measured. Rendering improvements will not necessarily resolve physics, scripting, animation, or other CPU bottlenecks.

Do not begin by porting the outdated OpenMW 0.46 Switch 1 fork. Use existing Switch ports as reference implementations for platform-specific adaptations, dependency patches, and performance optimizations.

## 2. vsgopenmw maturity and upstream compatibility

vsgopenmw replaces OpenSceneGraph with VulkanSceneGraph, rather than merely implementing a Vulkan backend for OpenGL.

It is the preferred starting point, but its maturity is a significant project risk.

Review:

- <https://github.com/vsgopenmw-dev/vsgopenmw/blob/master/VSG_MERGE_PLAN.md>

Previous research found that:

The documented working baseline was OpenMW 0.49.

Attempts to merge OpenMW 0.51 introduced approximately 174 compatibility workarounds.

Developers elected to merge upstream versions incrementally.

The documented baseline could load game cells but had an existing player movement issue.

vsgopenmw modifies some non-rendering engine functionality as well.

These findings came from development documentation, not an independently tested build. Determine whether they still reflect the current state of the repository.

Standard upstream OpenMW was at the 0.53 development stage during our research.

Do not attempt to simultaneously port vsgopenmw to Switch 2 and merge multiple years of upstream OpenMW changes. Establish a known working baseline first.

Also investigate why vsgopenmw maintains its own VulkanSceneGraph fork. Determine which modifications are mandatory before selecting a VSG version.

## 3. Ounce development environment

Ounce provides or documents support for:

- libounce: Switch 2 implementation of libnx APIs.

- devkitA64: ARM64 cross-compilation toolchain.

- OunceVK: native Vulkan through Mesa NVK.

- Vulkan 1.4 support.

- EGL and OpenGL through Zink.

- Existing devkitPro portlibs, including SDL2.

- CMake cross-compilation.

- Docker-based development.

- NRO homebrew executable packaging.

- Static and dynamic library configurations.

- Native Vulkan surface creation using VK_NN_vi_surface.

Ounce also documents an OUNCE_SHARED CMake option supporting conventional shared library names such as libvulkan.so.1.

Investigate shared versus static linking, but do not introduce dynamic linking unless it meaningfully simplifies the port. Start with whichever configuration is best supported by working Ounce examples.

The environment is initialized using:

```sh
source "$DEVKITPRO/switch2vars.sh"
```

Use the actual devkit examples and toolchain documentation as the source of truth.

## 4. Important discovery: vsgopenmw already integrates SDL2 and VSG

Initially, we investigated vsgSDL as a possible way to avoid writing a custom Switch 2 window backend for VulkanSceneGraph.

However, vsgopenmw already implements this integration internally.

Relevant source files:

```text
apps/openmw/vsgengine.cpp
components/vsgadapters/sdl/window.cpp
components/vsgadapters/sdl/window.hpp
```

The SDL window adapter is approximately 27 lines of code in the inspected revision.

It obtains required Vulkan instance extensions from SDL, creates a Vulkan surface, and wraps the resulting surface in vsg::Surface.

This means the engine already has the architectural separation necessary for a new platform.

Do not introduce vsgSDL as an additional dependency.

The inspected vsgSDL implementation also contained desktop-specific assumptions, unresolved merge conflict markers, and questionable Vulkan initialization ordering. It is useful as reference material only.

## 5. Principal identified blocker: SDL2 Vulkan support

Previous research inspected devkitPro's switch-sdl2 package, version 2.28.5-4.

Its Switch video backend appeared to:

- Implement OpenGL and EGL windowing.

- Require EGL initialization during window creation.

- Lack registered Vulkan surface creation callbacks.

Consequently, even though Ounce supports SDL2 and native Vulkan individually, the inspected SDL2 implementation did not expose native Vulkan through the standard SDL Vulkan API.

First verify whether Ounce now ships its own patched SDL2 implementation or whether another Switch 2 project has already solved this problem.

If not, the preferred solution is to extend SDL2's Switch platform backend to support native Vulkan.

The public APIs that must work include:

```text
SDL_Vulkan_LoadLibrary()
SDL_Vulkan_GetVkGetInstanceProcAddr()
SDL_Vulkan_GetInstanceExtensions()
SDL_Vulkan_CreateSurface()
SDL_Vulkan_GetDrawableSize()
SDL_Vulkan_UnloadLibrary()
```

Implement the corresponding internal SDL video driver callbacks where appropriate, rather than unnecessarily redefining SDL's public API.

The backend should:

- Support windows created with SDL_WINDOW_VULKAN.

- Avoid unnecessary EGL or OpenGL initialization.

- Provide required Vulkan instance extensions.

- Integrate Ounce's Vulkan loader.

- Create native Vulkan presentation surfaces.

- Report correct drawable dimensions.

- Preserve SDL input and controller handling.

- Handle window and surface lifecycle correctly.

Native surface creation should use Ounce's documented platform interfaces, including:

```text
VK_NN_vi_surface
vkCreateViSurfaceNN()
nwindowGetDefault()
```

Confirm exact signatures and initialization requirements against Ounce's working Vulkan examples.

### Alternative approach

If implementing a complete SDL Vulkan backend proves unnecessarily difficult, create the Vulkan surface directly inside vsgopenmw's existing SDL adapter.

SDL can potentially remain responsible for input and lifecycle events while Ounce handles native surface creation.

However, SDL's existing EGL-dependent window initialization would still need to be addressed or avoided.

Prefer the reusable SDL-level solution if practical. It could benefit other Switch 2 Vulkan ports and minimize modifications to the game engine.

## 6. VulkanSceneGraph supports external windowing

VulkanSceneGraph 1.0.9 exposes the following CMake option:

```text
-DVSG_SUPPORTS_Windowing=0
```

This disables its native platform window implementations and avoids desktop windowing dependencies such as XCB.

Its WindowAdapter abstraction allows applications to supply externally created Vulkan surfaces.

This is important because we may not need to implement a dedicated Switch 2 window backend inside VulkanSceneGraph itself.

An initial candidate build configuration is:

```sh
source "$DEVKITPRO/switch2vars.sh"

aarch64-none-elf-cmake \
  -S VulkanSceneGraph \
  -B build-vsg \
  -DCMAKE_BUILD_TYPE=Release \
  -DBUILD_SHARED_LIBS=OFF \
  -DVSG_SUPPORTS_Windowing=0 \
  -DVSG_SUPPORTS_ShaderCompiler=OFF

cmake --build build-vsg -j$(nproc)
```

This configuration has not been executed. Verify the compiler wrapper, CMake options, Vulkan discovery, and dependency requirements against the selected VSG revision.

Initially disable runtime shader compilation and use precompiled SPIR-V shaders for smoke tests.

Subsequently investigate runtime shader compilation, glslang, shader permutations, and caching as required by vsgopenmw.

## 7. Dependency strategy

The inspected vsgopenmw build configuration supported external installations of VulkanSceneGraph 1.0.9 and vsgXchange 1.0.3. It also retained some OpenSceneGraph header dependencies without requiring the compiled OSG rendering libraries.

Determine the exact dependency graph from the selected engine revision.

Expected dependencies to investigate include:

- VulkanSceneGraph and its custom fork.

- vsgXchange.

- SDL2.

- Vulkan headers and loader.

- glslang / SPIR-V tooling.

- Boost.

- Bullet.

- OpenAL Soft.

- FFmpeg.

- MyGUI or the fork's UI integration.

- Lua or LuaJIT.

- RecastNavigation.

- Compression and image libraries.

Use existing devkitPro portlibs where possible.

Avoid introducing a new dependency build system unless existing mechanisms prove inadequate.

Existing Switch 1 OpenMW ports provide useful dependency patches. Modern Switch 2 emulator ports may be even more useful because they already target Ounce, including FFmpeg, CMake, Vulkan initialization, and platform-specific memory-management workarounds.

Disable desktop launchers, editors, Qt, and unnecessary development tools for the initial game build.

Prefer standard Lua over LuaJIT if supported and if doing so avoids additional platform-specific work.

## 8. Proposed implementation roadmap

### Phase 1: Reproducible toolchain and native Vulkan baseline

Establish a Docker-based Ounce development environment.

Pin toolchain and dependency revisions.

Establish GitHub Actions CI.

Compile an existing Ounce native Vulkan example without modification.

Produce a downloadable NRO artifact.

Run it on physical Switch 2 hardware.

Enumerate Vulkan features, extensions, memory heaps, queue families, presentation capabilities, and device limits.

### Phase 2: SDL2 native Vulkan integration

Audit existing SDL2 implementations and Switch 2 ports for reusable Vulkan support.

Implement missing platform callbacks if necessary.

Build an SDL2 native Vulkan triangle application.

Verify controller input, presentation, drawable dimensions, and clean shutdown.

Confirm that the rendering path does not initialize or depend on OpenGL or Zink.

### Phase 3: VulkanSceneGraph

Audit vsgopenmw's custom VSG fork.

Cross-compile the appropriate VSG revision.

Disable native desktop windowing.

Use the SDL-backed external window adapter.

Render a textured 3D model using native Vulkan.

Verify shader loading and resource management.

Implement a draw-call-heavy benchmark representative of Morrowind's rendering workload.

### Phase 4: Engine dependencies

Cross-compile remaining dependencies.

Reuse existing Ounce and Switch port patches where applicable.

Cache reproducible dependency builds.

Resolve platform-specific threading, filesystem, memory, audio, and timing requirements.

Enable runtime shader compilation if required.

### Phase 5: Game engine

Cross-compile a known working vsgopenmw revision.

Add the minimum necessary platform-specific engine code.

Produce a standalone NRO.

Reach the main menu.

Load a save or start a new game.

Validate rendering, audio, controller input, scripts, physics, saves, and game assets.

### Phase 6: Performance and modernization

Profile actual gameplay in Balmora, Vivec, and densely populated interiors.

Measure CPU and GPU frame times independently.

Investigate draw-call batching, occlusion culling, command recording, shader compilation, and physics.

Evaluate existing Switch 1 performance patches.

Test handheld and docked configurations.

Establish mod compatibility.

Work toward newer upstream OpenMW versions incrementally.

## 9. Performance goals

These are aspirational targets, not established hardware benchmarks:

Native Vulkan rendering without Zink.

Stable 60 FPS at stock CPU/GPU clocks.

Native 1080p handheld rendering.

Higher-resolution docked rendering.

Reasonable distant terrain and object draw distances.

Persistent shader and pipeline caching where appropriate.

Compatibility with large mod projects such as Tamriel Rebuilt.

Multithreaded rendering and physics where beneficial.

Measure CPU frame time, GPU frame time, frame-time percentiles, draw calls, memory usage, shader compilation stalls, and stability.

A triangle demo alone is not sufficient evidence that the engine will perform well. Include a draw-call-heavy benchmark before making broader performance claims.

## 10. Engineering principles

Minimize divergence from upstream engine code.

Prefer reusable platform and middleware fixes over game-specific hacks.

Keep patches small, reviewable, and independently testable.

Pin dependency revisions and toolchain versions.

Automate compilation and artifact packaging.

Preserve native Vulkan throughout the rendering path.

Avoid speculative optimizations before profiling.

Separate platform porting from engine modernization.

Never claim hardware validation based solely on successful compilation.

Suggested initial repository layout:

```text
openmw-switch2/
├── .github/workflows/
├── Dockerfile
├── versions.env
├── scripts/
├── patches/
│   ├── sdl2/
│   ├── vsg/
│   └── dependencies/
├── tests/
│   ├── vulkan-smoke/
│   ├── sdl-vulkan/
│   ├── vsg-smoke/
│   └── draw-call-benchmark/
├── docs/
└── README.md
```

## Immediate assignment for the coding agent

Begin with repository and dependency inspection, not wholesale engine modification.

Inspect the current Ounce devkit and its native Vulkan examples.

Determine whether an Ounce-compatible SDL2 Vulkan backend already exists.

Inspect current vsgopenmw and its custom VulkanSceneGraph dependency.

Identify a known working engine revision and its exact dependency versions.

Produce a concrete implementation plan identifying files to change, dependencies to build, and existing code to reuse.

Establish a reproducible CI build for a native Vulkan NRO smoke test.

Proceed toward SDL2/Vulkan integration and a VSG rendering demonstration.

The first meaningful milestone is a reproducibly compiled VulkanSceneGraph application running through SDL2 and native Vulkan on physical Switch 2 hardware.

All research so far has been source-level investigation. No project code has been written, no cross-compilation has been performed, and no proposed configuration has been tested on hardware.

Treat previous findings as leads to verify, not guarantees. Report unexpected findings and architectural blockers before committing to unnecessary rewrites.
