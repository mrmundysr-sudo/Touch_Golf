# Touch Golf - technical foundation

An independent, lightweight Godot 4.7 golf engine for Android and iOS. Standard (non-.NET) Godot, GDScript, the
GL Compatibility renderer, no physics engine for the ball, no network services. Nothing from Heckle Golf Simulator
(GPL-2.0) is used; the only third-party gameplay code is the MIT-licensed OpenFairway physics model, ported.

## Why this shape

| Decision | Reason (evidence in docs/PERFORMANCE.md and docs/HECKLE_EVALUATION.md) |
|---|---|
| Standard Godot + GDScript, not .NET | Same toolchain as Touch One / Touch Chess; Touch Share v2 and our other libraries are GDScript; no .NET runtime in the APK; iOS C# needs NativeAOT and Apple-side builds. The physics port runs a full shot in 14 ms (one-off) and costs ~0.1 ms per frame live. |
| GL Compatibility renderer | Widest device coverage (OpenGL ES 3 / WebGL 2); the illustrated look does not need Vulkan features; it is the renderer that works on the test iMac (Vulkan pipelines fail on its NVK driver). |
| Analytic ball simulation (no Jolt) | The ball only needs height, normal, surface and tree queries; a custom 120 Hz integrator against the height field is cheaper, deterministic and replayable for multiplayer. Jolt (built into Godot 4.4+) stays available for future props. |
| Own terrain mesh (no Terrain3D) | One hole is a 60 k-triangle grid built in ~45 ms. Terrain3D (MIT) is unused even inside Heckle; consider it only for very large open worlds. |
| Own camera rig (no Phantom Camera) | ~150 lines cover address / follow / high / overhead / putting views. Phantom Camera (MIT) is a fine optional upgrade. |
| Courses as compact data | ~10 KB per hole vs 63 MB per generated Heckle course; downloadable and shareable without an app update. |

## Modules

```
scripts/physics/ball_physics.gd   TGBallPhysics  OpenFairway port: aerodynamics (Reynolds Cd/Cl, Magnus, spin decay),
                                                  Penner bounce, spin-aware friction, surfaces, regime calibration, wind
scripts/physics/ball_sim.gd       TGBallSim      120 Hz stepping over a course: flight, bounces, roll, trees, cup, water
scripts/course/hole_data.gd       TGHoleData     compact hole description + binary encode/decode (docs/COURSE_FORMAT.md)
scripts/course/hole_generator.gd  TGHoleGenerator seeded procedural hole (dogleg, fairway, green, bunkers, pond, tee)
scripts/course/course.gd          TGCourse       rebuilds 1 m surface map, 2 m height field (green/tee/bunker/pond shaping),
                                                  vegetation layout; height()/normal()/surface()/trees_near()/cup_position()
scripts/course/course_view.gd     TGCourseView   terrain mesh, pond, instanced trees, flag, cup, tee markers
scripts/render/environment_setup.gd TGEnvironment paper sky, sun + shadows, ambient, paper finishing pass, pencil texture
shaders/*                         illustrated look (docs/ART_PIPELINE.md)
scripts/character/golfer.gd       TGGolfer       humanoid-named rig, slots, animation library, impact signal
scripts/game/clubs.gd             TGClubs        club set, shot shaping (power, accuracy, spin, lie), simulated carry tables
scripts/game/swing_input.gd       TGSwingInput   pull-down / flick-up touch swing + one-button mode
scripts/game/camera_rig.gd        TGCameraRig    camera perspectives
scripts/game/golf_game.gd         TGGolfGame     the playable hole: phases, strokes, penalties, scoring
scripts/ui/hud.gd                 TGHud          paper-card HUD, meter, spin pad, scorecard
```

Data flow for one shot: touch -> `TGSwingInput.swung(power, accuracy)` -> golfer `swing()` -> golfer `impact` ->
`TGClubs.shot()` -> `TGBallPhysics.launch()` -> `TGBallSim.hit()` -> stepped in `_physics_process` -> `came_to_rest`
-> rules (holed / water / out of bounds / tap-in) -> next shot. The character never influences the ball.

## Determinism and multiplayer (planned, Touch Share v2)

Everything a shot depends on is small and numeric: hole id (or seed), ball position (3 floats), club id, power,
accuracy, spin (2 floats), and the shot's random seed (overswing error, canopy deflection). A remote shot is therefore
one compact frame (~20 bytes); the receiving device re-simulates it locally and shows the same flight. Because float
results can differ across CPUs, the shooter also sends the final rest position (and result code) as the authoritative
delta, exactly like Touch One's ACT + STATE frames: the replay is cosmetic, the rest position is truth. Turn order,
scores and penalties are derived from that log, so reconnection is "send me the log since index N" (Touch One's
RECOVER). Holes travel as their compact bytes or as a seed. No server state beyond the existing Touch Share relay.

## Offline single player

Everything runs locally; no account or network is needed. Network is only for Touch Share sessions and optional
course downloads.

## Testing

| Test | What it proves |
|---|---|
| `tests/test_physics.gd` | port matches upstream OpenFairway's own benchmark (carry within ~1 %), spin / wind / rough / sand / putting behave |
| `tests/test_course.gd` | deterministic generation, ~10 KB holes, lossless round trip, playable rebuilds for several seeds |
| `tests/test_clubs.gd` | club distances from the physics, auto club choice |
| `tests/test_play.gd` | the real game played start to finish with real touch gestures through the input system (needs a display / xvfb) |
| `tools/bench.gd`, `tools/floor_bench.gd` | rendering cost per view and setting, baseline of the machine |
