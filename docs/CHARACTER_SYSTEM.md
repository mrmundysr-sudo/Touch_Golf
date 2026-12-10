# Reusable 2.5D skeletal character system (proof of concept)

Goal: characters made in Touch Character Studio (or by the art team) plug into the game and inherit every existing
animation - no new animation frames per character. Proven here with one full golf swing and two visually different
characters (Matthew, Riley) playing the **identical** motion file.

Status (9 Dec 2026): one animation (full swing, face-on). Default golfer in the game. Fallbacks kept:
`TG_GOLFER=drawn` (drawn-frame golfer), `TG_GOLFER=rig` (3D placeholder). `TG_GOLFER=riley2d` plays as Riley.

## Three independent layers

| Layer | What | Where | Knows about golf? |
|---|---|---|---|
| **Character** (art) | Body-part images + joints, format `touch-character2d/1` | `assets/characters2d/<id>/` | no |
| **Motion** (animation) | Bone directions over time, format `touch-motion2d/1` | `assets/motion/*.json` | no (markers are just named frames) |
| **Rig runtime** | `TGCharacter2D` (Skeleton2D / Bone2D + parts), `TGPoseSolver2D` (retargeting, IK), `TGMotion2D` (sampling, blending) | `scripts/character/rig2d/` | no |
| Game wrapper | `TGRigGolfer`: power -> backswing, swing speed, `impact` event, face-on card in the 3D course | `scripts/character/rig_golfer.gd` | yes |

Another Touch game reuses `rig2d/` + any character asset + its own motion files; only the wrapper is golf-specific.

## Skeleton `humanoid2d/1`

Bones (parent): hips (root), torso (hips), head (torso), upper_arm_l / forearm_l (torso / upper_arm_l),
upper_arm_r / forearm_r, thigh_l / shin_l (hips / thigh_l), thigh_r / shin_r. A prop (club) attaches to the hands.
`_l` = the character's left side (seen on the right of a front view); for a right-handed golfer the left arm leads.

## Character asset `touch-character2d/1` (what Touch Character Studio exports)

```
assets/characters2d/<id>/
  character.json
  pelvis.png torso.png head.png upper_arm_l.png forearm_l.png upper_arm_r.png forearm_r.png
  thigh_l.png shin_l.png thigh_r.png shin_r.png          (RGBA, transparent background, front view)
```
`character.json`:
```json
{ "format": "touch-character2d/1", "id": "riley", "name": "Riley", "skeleton": "humanoid2d/1",
  "height_m": 1.80, "pixels_per_metre": 272.2, "view": "front",
  "joints": { "hip_c": [0,0], "shoulder_c": [0,-128], "neck": [0,-136], "head_top": [0,-242],
              "shoulder_l": [64.8,-128], "elbow_l": [...], "hand_l": [...], "shoulder_r": [...], ...,
              "hip_l": [...], "knee_l": [...], "ankle_l": [...], "sole_l": [...], ... },
  "parts": { "torso": {"texture": "torso.png", "pivot": [x,y], "tip": [x,y], "z": 3}, ... },
  "club": "../shared/club_iron.json" }
```
* `joints`: the rest pose (front, arms out), pixels relative to the hip centre, y down. Bone lengths come from here,
  so a taller / wider / shorter character simply has different joints.
* `parts.<part>.pivot` / `tip`: in the part image's own pixels, the joint the part rotates about and the joint it
  points to (forearm: elbow -> hand). Parts are drawn in any orientation; the runtime aligns pivot->tip with the bone.
* Parts should overlap their neighbours a little at each joint (no gaps when bones rotate). `z` = draw order.
* Clothing / skin variations are separate part images (or recoloured ones); a head swap is one file + its pivot.

## Motion `touch-motion2d/1`

Per frame (24 fps here): global screen-space angle of each bone (degrees; 0 = right, 90 = down; face-on view),
`lengths` (on-screen length / full length: foreshortening of limbs that point at / away from the camera), `hands`
(where the hands are), `root` (hip centre), `ankle_l` / `ankle_r` (planted feet), `turn_torso` / `turn_pelvis`
(width ratios = body turn, drawn as horizontal squash), `club` (prop angle) and `markers` (address, takeaway, top,
impact, finish). Positions are normalised by the reference's leg length, so they scale to any character.

## Retargeting and constraints (TGPoseSolver2D)

* Angles are proportion-free: each character uses its own bone lengths.
* Hands: both arms are solved to the `hands` position (the lead hand holds the club; the trail hand is placed on the
  grip just below) - both hands stay on the club in every frame (test: 0.00 px).
* Feet: legs reach the `ankle` targets; the lead foot is planted for the whole swing, the trail foot until impact,
  then rolls as in the reference (test: 0 % slide through impact).
* Limbs that point towards / away from the camera foreshorten (parts stretch along the bone) instead of bending
  sideways - the right look for a face-on 2D drawing.

## How the swing data was made (tools/motion)

1. `track_video.py`: MediaPipe Pose (Apache-2.0; run offline as an analysis tool, never shipped) on
   `01_full_swing_face_on.mp4` - the anatomical skeleton render was tracked in all 193 frames.
2. Checked by eye (overlays): legs, hips, spine reliable; the arm crossing the body is lost (hangs at the hips); the
   club is not tracked at all.
3. `build_animation.py` + `keys/01_full_swing_face_on.json`: hands = the reliable wrist (continuity rule) with a manual
   key at frame 120; club angle = 24 hand-placed keys read from protractor crops; feet planted; light smoothing.
4. Markers: top 100, impact 130 (club passing its address angle), finish 184.

Game timing (fun over realism): backswing follows the player's pull; downswing 3.4x and follow-through 2.2x the
reference (which is recorded slowly); `impact` fires as the motion crosses the impact marker and launches the 3D ball.

## Tests

`tests/test_rig2d.gd` (headless): both characters load; trail hand on the grip in every frame; lead foot planted
through impact; club back at the ball at impact; same normalised impact position for both characters from one file.
`tools/rig_preview.gd` (key-frame sheet), `tools/rig_movie.gd` (side-by-side swing, recordable).

## Known limitations of the proof of concept

* Body parts come from the studio's small T-pose (about 290 px tall) upscaled 2x: soft, and the white joint markers
  painted on it were removed by inpainting (faint smudges remain). Proper part art would fix this
  (docs/ART_ASSET_REQUESTS.md).
* Front-view parts only: the body turn is shown by squashing torso / pelvis width; at the finish (body side-on)
  this reads as a flattened front view. Side / three-quarter part views would improve the finish.
* The shin part includes the foot, so the foot tilts with the shin.
* Riley = Matthew's body parts recoloured + a head from the heads sheet + wider shoulders / hips: distinct, but not
  a fully different drawn body yet.
* Only the full swing; putts and chips play the same motion with a shorter backswing / follow-through.
  Reactions (drawn portraits) are not shown for the skeletal golfers yet.
* Not tested on a phone.
