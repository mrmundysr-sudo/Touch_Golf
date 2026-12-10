# Touch Golf (Mundy Morning Studios) - technical foundation, 0.1.0-poc

A lightweight golf engine for Android and iOS in Godot 4.7 (standard build, GDScript, GL Compatibility).
One fully playable, procedurally generated par-4 hole with temporary pencil-style art.

**Verified on the Ubuntu iMac desktop (not on phones):** procedural terrain with elevation, fairway, rough, deep
rough, green, fringe, bunkers, pond and trees; a full tee-to-green hole played with real touch gestures (driver,
9-iron, putts, holed, scorecard); automatic club choice; ball flight, bounce and roll from the OpenFairway physics
model (MIT, validated against upstream's benchmark); wind in the physics; tap-in rule; strokes, par and result;
placeholder golfer animations (address, backswing scrubbed by power, swing, putt, celebrate / frustration);
landscape HUD; portrait play (but the HUD is too small in portrait - a portrait layout is still to do).

**Implemented, not yet exercised by a test:** water and out-of-bounds penalties and drops, one-button (hold Space)
swing, spin pad, manual club change and aim buttons, camera perspective cycling, "Play again" / "New hole".

| | |
|---|---|
| Hole data | ~10 KB per hole (compact format, docs/COURSE_FORMAT.md) |
| Load to first shot | 0.96 s on the test iMac |
| Android release APK | 27.0 MB (arm64) |
| Tests | physics vs upstream benchmark (21 checks), course data (17), clubs, real touch-gesture play-through |

## Run
```bash
godot --path .                     # play (mouse = touch); keys: arrows aim, Q/E club, C view, hold Space = one-button swing
TG_SEED=7 godot --path .           # another hole;  TG_LOW=1 low-quality tier;  TG_VIEW=2 overhead
```
## Test
```bash
tools/check_scripts.sh godot
godot --headless --path . -s tests/test_physics.gd
godot --headless --path . -s tests/test_course.gd
godot --headless --path . -s tests/test_clubs.gd
xvfb-run -a godot --path . --resolution 1280x720 -s tests/test_play.gd -- --out=captures/play
```

## Characters
Default golfer: the reusable 2D skeletal system (docs/CHARACTER_SYSTEM.md) - Matthew v2 (high-resolution parts,
3/4 and side views, expressions, four clubs); `TG_GOLFER=riley2d` plays as Riley and `TG_GOLFER=rig:matthew_v1` as
the earlier Matthew, all with the same animation data. Fallbacks: `TG_GOLFER=drawn` (drawn-frame golfer), `TG_GOLFER=rig` (3D
placeholder). Art wish list: docs/ART_ASSET_REQUESTS.md. Character standard v2 (views, expressions, hands, feet; templates,
importer, validator): docs/CHARACTER_STANDARD.md; artwork prompts: docs/ART_GENERATION_PROMPTS.md; lessons and improved prompts: docs/CHARACTER_ART_PRODUCTION.md.

## Studio art (provisional)
Drawn trees / bushes, graphite ground from the terrain swatches, and drawn golfers (Matthew; Sam as a second golfer)
from the owner's art pack - see docs/ART_PIPELINE.md and docs/CHARACTERS.md. `TG_GOLFER=blue` plays as Sam,
`TG_GOLFER=rig` uses the old 3D placeholder.

## Source art uploads
`.touch-uploads/` and the `*.touchmanifest` files are the owner's chunked art packs (Environment / UI art, Characters /
Motion). They are source material, not game assets; derived game assets are extracted into the project separately.

## Documents
* docs/HECKLE_EVALUATION.md - the Heckle Golf Simulator evaluation, licensing audit and recommendation
* docs/ARCHITECTURE.md - engine design, modules, multiplayer plan
* docs/COURSE_FORMAT.md - compact courses, OpenStreetMap plan and data licensing
* docs/CHARACTERS.md - golfer architecture and Touch Character Studio plan
* docs/ART_PIPELINE.md - illustrated shading approach and art handover
* docs/PERFORMANCE.md - measurements and optimisation plan
* docs/ROADMAP.md - recommended next phases
* licenses/THIRD_PARTY.md - third-party components and obligations

## Known limitations
* Not tested on a physical Android or iOS device; no iOS build yet; no CI yet.
* Placeholder golfer (primitive shapes, hand-authored poses); placeholder art palette and textures.
* Single hole only; no audio; no multiplayer yet (designed for Touch Share v2, docs/ARCHITECTURE.md).
* Frame rate on the 2012 test GPU is low (Standard 18 FPS at 720p); phone performance unknown until measured.
