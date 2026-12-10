# Touch Character Standard v2 (`touch-character2d/2`)

The reusable character format for the shared 2D skeletal rig (`scripts/character/rig2d/`), used by Touch Golf and
meant for Touch Character Studio and every other Touch game. A character made to this standard inherits **every**
animation on the `humanoid2d/1` skeleton: there are no per-character keyframes or frames.

Single source of the numbers: `tools/character/standard.py`. Everything below is generated from it or checked
against it.

## 1. Reference figure

| | |
|---|---|
| Height | **1600 px** from the sole to the top of the head = 1.80 m -> **888.89 px per metre** |
| Pose | standing straight; arms hanging at the sides, a little away from the body; feet hip-width apart |
| Coordinates | joint pixels relative to the **hip centre**, y down |
| Sides | `_l` = the character's LEFT (screen right in a front view). A right-handed golfer's left side leads |
| Facing | three-quarter and side views face **screen right** (the target in the face-on golf view); the runtime mirrors them |

Rest joints (px): hip_c (0,0), crotch (0,95), shoulder_c (0,-560), neck (0,-600), head_top (0,-850),
shoulder_l (180,-545), elbow_l (200,-265), wrist_l (215,-25), grip_l (220,70), hip_l (85,15), knee_l (95,375),
ankle_l (100,700), toe_l (100,745), sole_l (100,750); `_r` mirrors x.
A taller, shorter, broader or slimmer character keeps the format and changes these joints: bone lengths come from
the joints, so the same motion fits any body.

Characters may define **their own joints** (proportions) and **draw order** - Matthew v2 does (from his A-pose).
Bone lengths always come from the character's joints, so the importer scales every part so that its pivot -> tip
matches its own bone.

## 2. Parts

Every part is drawn **upright as it hangs on the standing figure**, on a canvas of exactly this size, with its pivot
(the joint it rotates about) and tip (the next joint) at these pixels. The runtime aligns pivot -> tip with the bone.
Templates for each part and view: `docs/character_standard/templates/<view>__<part>.png`.

| # | part | views | canvas px | pivot | tip | bone px | z | contains |
|---|---|---|---|---|---|---|---|---|
| 1 | head | front, three_quarter, side | 340x400 | 170,330 | 170,80 | 250 | 12 | head, hair and neck down to the collar line; ears |
| 2 | torso | front, three_quarter, side | 460x720 | 230,640 | 230,80 | 560 | 4 | shirt from the collar to just below the belt line, **no arms**; rounded shoulder caps |
| 3 | pelvis | front, three_quarter, side | 360x260 | 180,70 | 180,165 | 95 | 3 | belt and trousers from the waist to the top of the thighs |
| 4 | upper_arm_l | front | 170x400 | 85,60 | 85,341 | 281 | 7 | left sleeve and upper arm, rounded at both ends |
| 5 | forearm_l | front | 150x340 | 75,50 | 75,290 | 240 | 8 | left forearm to the wrist, **no hand** |
| 6 | hand_l | front | 150x200 | 75,45 | 75,140 | 95 | 10 | left hand (glove) **closed around a vertical grip**, grip not drawn; pivot = wrist end, tip = the far end **along the grip axis** (the runtime lays the hand along the club shaft) |
| 7 | upper_arm_r | front | 170x400 | 85,60 | 85,341 | 281 | 5 | right sleeve and upper arm |
| 8 | forearm_r | front | 150x340 | 75,50 | 75,290 | 240 | 6 | right forearm to the wrist, no hand |
| 9 | hand_r | front | 150x200 | 75,45 | 75,140 | 95 | 11 | right hand (bare) closed around a vertical grip |
| 10 | thigh_l | front | 220x470 | 110,55 | 110,415 | 360 | 2 | left trouser leg, hip to just below the knee |
| 11 | shin_l | front | 180x420 | 90,50 | 90,375 | 325 | 1 | left trouser leg, knee to the hem over the shoe |
| 12 | foot_l | front | 220x160 | 110,40 | 110,85 | 45 | 0 | left shoe seen from the front, toe turned out slightly |
| 13-15 | thigh_r, shin_r, foot_r | front | as _l | | | | 2/1/0 | right leg |

**Overlap rule.** Each canvas has margin past its joints (about 40-80 px): an upper arm continues past the shoulder
pivot into a rounded cap, a thigh continues above the hip, a shin's top tucks under the thigh. Rotating bones then
never open a gap. Draw the rounded overlap ends as if the part continued under its neighbour; z-order hides them.

**Z-order** (higher in front): foot 0, shin 1, thigh 2, pelvis 3, torso 4, trail arm 5-6, lead arm 7-8, club 9,
hands 10-11 (the trail hand over the lead hand, as in an overlapping grip), head 12.

## 3. Views (body turn)

The motion carries the measured body yaw (`yaw_torso`, `yaw_pelvis`, signed degrees: negative = turned away from
the target in the backswing, positive = towards it after impact). The solver picks per part:

| |yaw| | view | notes |
|---|---|---|
| < 22 deg | front | the remaining turn is shown by squashing the width (the measured turn ratio) |
| 22-60 deg | three_quarter | mirrored when turned away from the target |
| > 60 deg | side | finish: chest facing the target |

The head stays on the ball through the backswing (a quarter of the torso yaw) and turns with the body after impact.
Arms, hands and legs are front-only; their direction comes from the bones. A missing view falls back to the nearest
drawn one (side -> three_quarter -> front), so a character with only front parts still works (v1 behaviour).

## 4. Expressions

Front heads on the head canvas, same pivot and tip as `head/front`: **neutral, focused, happy, cheering,
disappointed, surprised**. The golf wrapper shows focused at address, happy / cheering / disappointed / surprised
after the shot (game reactions), neutral otherwise. Missing expressions keep the current head.

## 5. Props (clubs)

Drawn **shaft vertical, grip at the top, 1 px = 1 mm**: driver 1145 mm (canvas 200x1200), 7-iron 950 (170x1000),
wedge 905 (170x960), putter 870 (200x920). Pivot = lead-hand grip point 40 mm below the butt, tip = the bottom of the
head. `touch-prop2d/1` JSON: `{texture, pivot, tip, length_m, z}`; the runtime scales it to `length_m` for any
character size.

## 6. Package layout

```
<id>/
  character.json              touch-character2d/2 manifest (below)
  front/<part>.png            15 parts
  three_quarter/{head,torso,pelvis}.png
  side/{head,torso,pelvis}.png
  expressions/{neutral,focused,happy,cheering,disappointed,surprised}.png
shared/clubs/<kind>.png + <kind>.json
```
PNG, RGBA, sRGB, transparent background, no joint markers, no text, no drop shadows (the game adds its own).

```json
{ "format": "touch-character2d/2", "id": "matthew", "name": "Matthew", "skeleton": "humanoid2d/1",
  "height_m": 1.8, "pixels_per_metre": 888.89,
  "joints": { "hip_c": [0, 0], "crotch": [0, 95], "...": [] },
  "parts": { "torso": { "views": {
      "front":         { "texture": "front/torso.png",         "pivot": [230, 640], "tip": [230, 80], "z": 4 },
      "three_quarter": { "texture": "three_quarter/torso.png", "pivot": [230, 640], "tip": [230, 80], "z": 4 },
      "side":          { "texture": "side/torso.png",          "pivot": [230, 640], "tip": [230, 80], "z": 4 } } },
    "...": {} },
  "expressions": { "happy": { "texture": "expressions/happy.png", "pivot": [170, 330], "tip": [170, 80] } },
  "props": { "club": "../shared/clubs/iron7.json" } }
```
`touch-character2d/1` (front-only, forearm includes the hand, shin includes the foot) still loads; it is read as v2
with front views only.

## 7. Pipeline and validation

| Step | Tool |
|---|---|
| Templates, assembly guide, TEST fixture | `tools/character/make_templates.py templates|guide|fixture` |
| Raw generated art -> corrected parts (recipe: background / checkerboard removal, mirror, erase, fade, patch, colour match, pivots, joints) | `tools/character/prep_art.py <recipe.json> <raw_dir> <out>`; `--grid` for measuring |
| Artwork -> package (alignment, scale, never upscales) | `tools/character/import_parts.py <art_dir> <out> --id --name` |
| File checks | `tools/character/validate_character.py <package> [--strict]` |
| Reference sheet of a package (assembled + exploded) | `tools/character/make_templates.py guide <png> <package>` |
| Runtime checks | `tests/test_rig2d.gd` (fixture: views, mirroring, expressions, hands, feet) |
| Key-pose sheet / in-game capture | `tools/rig_preview.gd --chars=...`, `TG_GOLFER=<id or res://...json> tools/rig_game_capture.gd` |

Validation requirements a package must pass before it ships:
1. `validate_character.py` - 0 errors: manifest complete, every texture RGBA, nothing touching the image border,
   pivots and tips on the drawing, pivot -> tip within 4 % of the bone (else stretched), no light background fringe,
   no saturated marker colours.
2. `tests/test_rig2d.gd` with the package added - both hands on the club in every frame (< 1 px), lead foot planted
   through impact, shins ending on the feet, club back at the ball at impact.
3. Visual review in the running game (`rig_game_capture.gd`, portrait and landscape): address, backswing, top,
   downswing, impact, follow-through, finish, putting stance; no visible seams at shoulders, elbows, wrists, hips,
   knees, ankles; view switches read as a turn, not a pop; consistent line weight and shading across parts.
4. Owner sign-off on the art.

Rendering: in Touch Golf the character is shown as a 2D overlay matched to its 3D card (crisp, anti-aliased,
not affected by the post pass). v2 characters are drawn at 1600 px and scaled to the game's render resolution (`TGRigGolfer.RENDER_PPM`,
360 px/m) with mipmapped textures (the importer writes `.import` files with mipmaps on), so the source detail is
kept without aliasing.
