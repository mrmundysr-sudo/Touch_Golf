# Heckle Golf Simulator - technical, gameplay and licensing evaluation for Touch Golf

Evaluated on the owner's Ubuntu iMac (Ubuntu 26.04, 4 cores, 22 GB RAM, GeForce GTX 660M with the open-source
nouveau / NVK drivers), 9 December 2026. Evidence (logs, screenshots, the harness) lives outside both repositories in
`~/MundyMorning/eval/touchgolf-eval/` so that no Heckle code or art enters Touch Golf. Heckle's repository was not
modified.

## 1. Verdict

**Do not adopt Heckle. Build Touch Golf independently on permissively licensed components** (done for the prototype:
`docs/ARCHITECTURE.md`).

1. **Licence.** Heckle is **GPL-2.0** (its own README wrongly says its OpenShotGolf lineage is MIT; OpenShotGolf is
   GPL-2.0 too). Shipping any of its code in Touch Golf would require releasing Touch Golf - and our proprietary Touch
   technologies linked into it - under the GPL. Several bundled assets have no usable licence at all (section 6).
2. **Size and weight.** Heckle's own v0.195.8 release (7 Dec 2026) is **978 MB on Android (AAB) and 935 MB on iOS**
   (472 MB three weeks earlier). On this machine a course frame drew **4.1 M triangles / 476 draw calls on Low** and
   **10.2 M triangles / ~2,100 draw calls on High**, with 437-601 MB of video memory and 537-581 MB of static memory.
3. **Fit.** Most of it is simulator infrastructure we do not want on phones: Bluetooth / TCP launch monitors, MediaPipe
   swing analysis with Python and Node servers, Firebase accounts and cloud services, career and tournament systems.
4. **What is valuable is not Heckle's.** The ball physics come from OpenFairway (MIT) - available directly from
   upstream, newer (1.0.2 vs Heckle's 0.5.3 copy) and without Heckle's GPL modifications. We ported that.

## 2. Setup and build (verified)

| Item | Result |
|---|---|
| Repository | https://github.com/mmancl/HeckleGolfSim, cloned in full with submodules. **Upstream commit `5eb50f79e9f6320afdf8b3e863f5f06b756e49cf`** (2026-12-07, version v0.195.8). Working tree 2.8 GB, 7,329 files |
| Engine | Godot **4.7.2 .NET** (official build) installed separately in `tools/godot-4.7.2-mono/`; existing Godot 4.7.2 untouched. .NET SDK **9.0.321** installed user-locally in `~/.dotnet` |
| C# build | `dotnet build` - **succeeded, 0 warnings, 0 errors, 21 s** |
| First import | 2 min 18 s, only UID / phantom-camera warnings |
| Launch | Vulkan (Forward+ and Mobile) **fails on this GPU** (NVK GK107: "Couldn't create Vulkan pipelines, VkResult -13") - a driver limitation, not Heckle's. Runs with `--rendering-driver opengl3` (Compatibility). No code changes were needed |
| Linux quirks found | Startup scans Bluetooth (BlueZ "operation already in progress"), starts two Python camera servers (pose + putting camera) that fail without OpenCV - harmless. Game forces fullscreen |
| Desktop build | Exported Linux release: **684 MB** (551 MB data pack, 74 MB engine, 85 MB .NET runtime) in `eval/touchgolf-eval/build/linux/`; launches to the menu (15-17 FPS). Launcher: `run_heckle.sh` + desktop entry "Heckle Golf Simulator (evaluation)" |
| Screen lock note | The desktop session was locked during testing; GNOME throttles hidden windows to 1 FPS. All measurements use `--disable-vsync`, and input was injected at Godot's input layer (`Input.parse_input_event`) because the compositor drops synthetic OS input while locked. OS-level desktop automation was therefore **not** possible |

## 3. Gameplay tested (harness `eval/touchgolf-eval/tools/eval_driver.gd`)

Shots were delivered the way hardware delivers them: `LaunchMonitorManager.hit_ball` and the real GSPro Open Connect
TCP port 49152 (`{"Code":200,"Message":"GSProLM API Ready"}`), plus the `H` key.

| Area | Status | Evidence |
|---|---|---|
| Driving range | **Verified** | 8 shots. Driver 165 mph / 11.5° / 2200 rpm: 309.6 yd carry, 312.6 total, 6.4 yd right. 7-iron 120 mph: 163 yd. PW 100 mph: 126 yd. HUD shows carry / total / spin / offline |
| Club selection | **Verified** | `E` / `Q` keys (Dr -> 3w -> 5w ... 2H); on course the club is auto-selected by distance (Dr, 3w, 9i, Pw, Sw, Pt observed) |
| Power and direction | **Verified** | Slice (axis +18°): 211 yd carry, 57 yd right; hook mirrored; wormburner 2.5° launch stays low |
| Flight, spin, bounce, roll | **Verified** (numbers + screenshots) | Upstream OpenFairway model |
| Camera tracking | **Verified** (screenshots) | Phantom Camera follow + landing views |
| Fairway / rough / bunker / green | **Verified** in course play | Lies reported: teebox, fairway, rough, sand, fringe, green |
| Water hazards | Not observed | No shot found water |
| Putting and chipping on course | **Verified** | Sand-wedge chips and putter strokes holed out |
| Putting / chipping mini-games | **Verified** | Putting Practice: 2 simulated putts, last ended 2.4 ft from the cup. Chipping Practice: 2 chips to the 25 yd island green, both on (100 %). Shape Practice also launched; 5 challenges in the menu |
| Wind | **Verified present** (round wind 4-14 mph); effect not isolated |
| 18-hole round | **Not completed** | OSM gave Pebble Beach only 16 holes; the 24-hour OSM rate limit blocked a second course; course play ran at ~1 FPS (High) / ~7 FPS (Low) here. Holes 1-2 played fully with 3 players |
| Scoring and rules | **Verified** for 2 holes | Scores 5/5, 7/5, 8/7 recorded; scorecard; "Stay Up" turn order; automatic concession at 10 strokes exists in code |
| Multiplayer, local | **Verified** | 2 humans + 1 computer (scratch) took turns correctly |
| Multiplayer, online | **Not tested** | Requires Google / Firebase sign-in to Heckle's cloud project |
| Save and resume | **Verified** | Auto-save after each hole; resumed via History at hole 3 with totals 10 / 12 / 15 restored |
| OSM course download | **Verified** | "Pebble Beach Golf Links" searched, downloaded and generated in **197 s**; 16 of 18 holes (OSM lacks holes 11-12); tees invented; 63 MB on disk; then **rate-limited for 24 h** |
| Custom course creator | Partly | Builder opens; holes from downloaded courses can be combined (2 holes added); generation started but had not finished after ~7 min at this frame rate |
| Shot injection | **Verified** | LaunchMonitorManager signal, TCP 49152, `H` key |
| Stability | No crash in ~1.5 h of cumulative sessions (range ~7 min, rounds ~6 min each, menus, OSM 4 min, creator 7 min). Errors only from optional camera servers and Bluetooth |

### 3.1 Mini-games
Putting Practice (8 target holes 5-50 ft, stats for attempts / within 10 ft / within 5 ft / made), Chipping Practice
(island greens 25-200 yd), Loft Control, Shape Practice and Closest to Pin. The first two were played with the `H`
simulated-hit key; screenshots in `eval/touchgolf-eval/runs/minigame_3`, `minigame_4`.

## 4. Performance (this iMac; OpenGL Compatibility, 2560x1440 fullscreen, vsync off)

| Measure | Heckle |
|---|---|
| Startup to menu | ~10 s |
| Range load | 15.5 s |
| Course load (Play -> ball ready) | 13-15 s |
| OSM course generation | 197 s (Pebble Beach) |
| Menu | 12-18 FPS |
| Course, High | ~1 FPS; ~2,100 draw calls; 10.2 M triangles / frame; 601 MB VRAM; 581 MB static memory |
| Course, Low | 7.4 FPS average; 476 draw calls; 4.07 M triangles; 437 MB VRAM; 537 MB static memory |
| Exported desktop size | 684 MB |
| Upstream mobile builds | Android AAB 978 MB, iOS IPA 935 MB (v0.195.8) |

GPU utilisation could not be read (no counters for nouveau); CPU per-thread sampling showed the main thread mostly
waiting on presentation, i.e. GPU / fill bound. The GTX 660M on nouveau runs without reclocking, so absolute FPS
understates modern phones - but the triangle, draw-call and memory figures are hardware-independent and are far
above typical mobile budgets (~100-300 draw calls, < 1 M triangles, < 300-500 MB total memory on mid-range phones).

**Mobile suitability: not suitable as is.** Removing simulator components would help size but not the core cost:
the generated courses themselves (dense meshes, PBR textures, satellite images) are the weight.

Components that could be removed without affecting basic play: launch monitors (~20 k lines, Bluetooth), MediaPipe
golfer camera and putting camera (Python / Node servers, a 28 MB model), Firebase cloud / career / tournaments, the
heckler audio set (198 MB of WAV), `output/` (145 MB of showcase audio), `scratch/`, Terrain3D binaries (40 MB, unused),
Sky3D.

## 5. Component-by-component reuse assessment (for a commercial, proprietary Touch Golf)

| Component | Licence | Verdict | Notes |
|---|---|---|---|
| OpenFairway physics | MIT (upstream digitalhand/openfairway) | **Retained, from upstream - done** | Ported to GDScript (579 lines incl. simulator); matches upstream's benchmark within ~1 % carry. Do not take Heckle's modified 0.5.3 copy |
| Jolt physics | MIT (built into Godot) | Removed for the ball | Ball is analytic (OpenFairway uses its own integrator; Heckle uses Jolt only for collisions) |
| Terrain3D | MIT | Removed | Unused in Heckle's course generation (OsmMapLoader builds its own meshes); 40 MB of binaries |
| Phantom Camera | MIT | Optional | A 150-line rig covers our views |
| Sky3D | MIT (+ ESO image CC BY 4.0) | Removed | Replaced by a static paper sky |
| Course generation (OsmMapLoader.cs, 15 k lines) | GPL-2.0 | **Replaced** | Our compact format + generator; OSM import to be written independently from the public OSM data model |
| Golf rules, scoring, turns (MultiplayerManager, course_play) | GPL-2.0 | **Replaced** | Re-implemented (single-hole scoring, penalties, tap-in) |
| Multiplayer (Firebase) | GPL-2.0 + paid cloud | **Replaced** by Touch Share v2 | No accounts, no recurring cost |
| Shot injection / launch monitors | MIT-labelled addon (no named holder) / GPL glue | Removed | Not needed for touch play; GSPro Open Connect is a public protocol if a "hardware mode" is ever wanted |
| Audio and commentary | No provenance; AI voice clones | **Must not be used** | See section 6 |
| Android / iOS pipelines | GPL scripts, Gradle + MediaPipe AAR, cloud macOS | Replaced | Our CI pattern (Touch One / Touch Chess) |

**How much of Touch Golf already exists?** Functionally, Heckle contains most simulator features (15 of the 19 tested areas
fully verified, 1 partly). Legally reusable in a proprietary app: **0 % of Heckle's own code**. Reusable through
independent permissive components: the ball physics - about **18 % of the prototype's game code** (579 of 3,285
lines), but the most specialised part (aerodynamics, bounce and roll calibrated against measurements). Everything
else in the prototype was written new.

## 6. Licensing audit

| Item | Licence / status | Commercial use in Touch Golf |
|---|---|---|
| Heckle core (C# / GDScript, ~170 k lines app code) | **GPL-2.0** | No (copyleft) |
| OpenShotGolf (Heckle's origin) | **GPL-2.0** (Heckle's README says MIT - incorrect) | No |
| OpenFairway (bundled 0.5.3, modified) | MIT text without a copyright line; Heckle's modifications fall under its GPL project | Use upstream 1.0.2 instead (done) |
| Terrain3D, Sky3D, Phantom Camera | MIT (Phantom Camera's licence file is missing from the bundled copy; upstream ramokz/phantom-camera is MIT) | Yes, if ever needed, from upstream |
| shapespark low-poly plants | CC0 | Yes |
| Jolt / Godot | MIT | Yes |
| Fonts (`assets/fonts`) | OFL texts included | Probably, check each |
| Heckler voice lines (774 WAV) | Generated with Suno Bark; the toolkit clones voices from **YouTube clips** (examples: film characters, commentators); bundled presets `english_female`, `irish_accent2` have no provenance | **Must replace** (copyright / right of publicity) |
| Music (boogie_pecan_pie.mp3, menu_soundtrack.wav, minigames_music.mp3), SFX | No source or licence recorded; SFX fetched by a script | **Must replace** |
| Menu / tile art | Photographic / AI-style images incl. a **Titleist-branded ball** | **Must replace** (trademark, unknown rights) |
| Satellite imagery | **Esri World Imagery** downloaded and cached into courses; trees detected from it | **Not allowed** for redistribution |
| Course photos | Google Places API, Wikipedia / Wikimedia, scraped Bing results | **Not allowed** without per-image rights; Google terms forbid this use |
| OSM geometry | ODbL 1.0 | Allowed with attribution + share-alike for the derived course database |
| Elevation | USGS 3DEP (public domain), AWS Terrain Tiles (mixed, attribution) | Allowed with attribution |
| Real course names / likeness | Trademarks; famous courses license their likeness | Legal review or generic names |
| PBR ground textures (`*-bl` sets) | Look like freepbr.com assets (free licence, attribution / no-resale terms) | Verify before any reuse |
| MediaPipe models (Apache-2.0), node_modules | Mixed permissive | Not needed |

## 7. Clean-room path (requested)

* **Provided by permissive dependencies:** ball aerodynamics (drag / Magnus / spin decay from wind-tunnel fits), bounce
  (Penner model, spin-dependent COR), roll-out friction and surface presets, shot regime calibration - all OpenFairway
  (MIT). Camera follow (Phantom Camera, MIT), terrain streaming (Terrain3D, MIT), sky (Sky3D, MIT) if wanted.
* **Specific to Heckle's GPL code:** course generation from OSM, the course play loop, scoring / game modes / turn
  order / concessions, mulligans, club auto-selection, AI golfers, mini-games, career, cloud multiplayer, commentary
  engine, launch monitor glue, UI.
* **Reproduced without copying:** the prototype re-implements everything except the physics from first principles and
  public knowledge (rules of golf, OSM tagging conventions), with no Heckle code consulted beyond reading interfaces
  to drive the evaluation. Recommended for the team: keep Heckle's source out of Touch Golf work from here on.

## 8. Recommendation

Extract individual permissive components (done: OpenFairway physics), not the project. Continue with the Touch Golf
engine (`docs/ROADMAP.md`). Touch Golf Android size: **27.0 MB release APK today** (measured: arm64, engine 71 MB
uncompressed inside, game data < 0.5 MB). Estimates, not measured: ~20-24 MB per-device download from an AAB and
~12-15 MB with a custom engine build stripped of unused modules - versus Heckle's 978 MB AAB.
