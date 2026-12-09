# Touch Golf prototype - measured performance

Machine: the owner's Ubuntu iMac - GeForce GTX 660M (2012) on the open-source nouveau driver, which does not reclock
this GPU, OpenGL 4.3 / GL Compatibility renderer, 4 CPU cores. The desktop session was locked, so all runs use
`--disable-vsync`. **Not measured on any phone yet.** Treat absolute FPS here as a pessimistic proxy; the
hardware-independent numbers (triangles, draw calls, memory, sizes, load times) carry over directly.

## Baseline of the machine (`tools/floor_bench.gd`)

| Scene | 1280x720 | 2560x1371 |
|---|---|---|
| Empty 3D scene | 154 FPS | 40 FPS |
| + our environment, animated sky (first version) | 49 FPS | 27 FPS |
| + our environment, static sky (current) | 107 FPS | - |

## Game scene (`tools/bench.gd`, tee view, all settings on, 4-5 s per case)

| Version | 1280x720 | 2560x1371 | Triangles / frame | Draw calls |
|---|---|---|---|---|
| First playable (procedural noise strokes, 2 shadow splits, outlines in shadow pass) | 14.3 FPS | 8.6 FPS | 744 k (gameplay average) | 146 |
| Current, Standard tier | 18.1 FPS | 9.2 FPS | 486 k | 146 |
| Current, Low tier (`TG_LOW=1`: 75 % 3D scale, no tree outlines / paper pass) | 22.0 FPS | 14.1 FPS | 402 k | 142 |

Cost attribution (1280x720, tee view, no shadows / no paper pass, 57.9 ms total): trees ~34 ms (of which outline
hulls ~19 ms), terrain ~28 ms, everything else ~12 ms (machine floor ~9 ms). Video memory 45-46 MB at 720p
(124 MB at 2560x1371), static memory 42-50 MB.

For comparison, Heckle on Low on the same machine: 7.4 FPS at 2560x1440 with 4.07 M triangles, 476 draw calls,
437 MB VRAM, 537 MB static memory.

## Load and size

| Measure | Value |
|---|---|
| App start to first shot | 0.96 s (generate 37 ms, rebuild course 362 ms, build view 50 ms) |
| Hole data | 10.2-11.3 KB per hole |
| Physics | one full shot 14 ms in GDScript (C# upstream: 3.4 ms); live stepping ~0.1 ms / frame |
| Club tables | 0.55 s once per session (11 clubs x 7 simulated powers + putter) |
| Android release APK (arm64) | **27.0 MB** (`build/TouchGolf-release.apk`; engine 71 MB uncompressed inside, game data < 0.5 MB) |
| Android debug APK | 28.8 MB |
| Linux desktop build | 73.5 MB engine + 0.35 MB data |

## Next optimisations (by measured cost)

1. Distant trees as hand-drawn cards (billboards) and outlines only near the camera (chunked multimeshes with
   visibility ranges) - the biggest cost.
2. Terrain level of detail (coarser grid far from the camera; the mesh is 60 k triangles today).
3. 3D resolution scale tuned per device class (phones have high-DPI screens: 0.6-0.8 is usually invisible under the
   pencil look); keep the HUD at native resolution.
4. A custom export template without unused engine modules (size).
5. Measure on real devices (a mid-range Android and an older iPhone) before tuning further.
