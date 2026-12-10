# Third-party components in Touch Golf

Only permissively licensed components; nothing from Heckle Golf Simulator (GPL-2.0) is included.

| Component | Used for | Licence | Where | Obligation |
|---|---|---|---|---|
| Godot Engine 4.7.2 | engine | MIT (+ bundled third-party, see godotengine.org/license) | export templates | Include Godot's licence text in the app's credits / about screen |
| OpenFairway physics model (digitalhand/openfairway @ 4f3e11be) | ball flight, bounce, roll, surfaces | MIT | ported to `scripts/physics/ball_physics.gd` | Keep `licenses/OpenFairway-MIT.txt` with the app (credits screen) |
| Outfit typeface | HUD font | SIL OFL 1.1 | `assets/fonts/Outfit-Bold.ttf` | Ship `Outfit-OFL.txt`; do not sell the font on its own |

Studio artwork (Mundy Morning Studios art pack v1, provisional, owner-supplied) is used for trees, vegetation and
ground textures; its production readiness and licensing are the studio's to confirm (pack README).

Everything else (course generator, terrain, shaders, pencil texture, golfer rig and poses, HUD, tests, tools) is
original Mundy Morning Studios code written for this project.

Development tools only (not shipped): MediaPipe Pose (Apache-2.0, Google) and its pose_landmarker model, run
offline to measure the studio's reference videos (tools/motion/track_video.py); OpenCV, NumPy, SciPy, Pillow
(BSD / MIT-style) in the art and motion scripts.

Not used (evaluated): Terrain3D (MIT) - not needed for one hole; Jolt (MIT, built into Godot 4.4+) - the ball is
simulated analytically against the height field; Phantom Camera (MIT) - a 150-line camera rig was simpler.
They remain options; see docs/ARCHITECTURE.md.

Future data sources need their own terms: OpenStreetMap (ODbL 1.0: attribution, share-alike for the course
database), elevation (USGS 3DEP public domain; Mapzen/AWS Terrain Tiles mixed sources with attribution). Esri
World Imagery and Google Places must NOT be used (no redistribution rights). See docs/COURSE_FORMAT.md.
