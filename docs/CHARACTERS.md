# Golfer characters

## Architecture (implemented as a placeholder in scripts/character/golfer.gd)

* **Standard skeleton names.** Joints use Godot's `SkeletonProfileHumanoid` bone names (Hips, Spine, Chest, Neck,
  Head, Left/RightUpperArm, LowerArm, Hand, UpperLeg, LowerLeg, Foot). The placeholder is a node rig; a skinned
  character imported later (GLB/FBX) is retargeted to the same profile with Godot's BoneMap, so **one animation library
  drives every compatible body**.
* **Slots.** body, head (face), shirt, trousers, cap, shoes, club. Each slot is a list of meshes attached to joints.
  Swapping a body, outfit or face changes only that slot (`set_slot_color()` exists today; `set_slot_mesh()` follows
  with real assets).
* **One animation library (`golf/…`)**: address (breathing loop), backswing (scrubbed live by the player's pull-down
  power), downswing (impact event at 0.22 s), putt_back / putt_through, watch, celebrate, frustrated, walk, stand.
  Chipping uses the swing scaled by power (a dedicated chip clip slots in the same way).
* **Independent of physics.** The game calls `address()`, `backswing(power)`, `swing()`; the golfer emits `impact`
  and the game launches the ball. A fallback timer launches it if a character has no event, so art can never change
  a shot's outcome - also essential for multiplayer replays.

## Bringing in the studio's AI-created characters and motion

1. Characters: rigged humanoid GLB (any skeleton) -> import -> BoneMap to SkeletonProfileHumanoid -> slots by mesh name.
2. Motion: AI video-to-motion or text-to-motion output (BVH / FBX / GLB) -> retarget to the profile -> one Animation per
   clip in the `golf` library, same names. Add a method key named `_emit_impact` at the contact frame.
3. Style: the toon/hatch shader (`shaders/toon.gdshader`) plus outline pass gives graphite contours; final looks may
   use painted textures with the same lighting-to-hatching approach.

## Touch Character Studio (future)

* Faces from photographs: stylise the photo into the studio's pencil look (2D), then project it onto a shared head
  mesh as a face decal / texture slot. No 3D face reconstruction needed for the illustrated style, which keeps
  privacy and size manageable (process on device; store a small texture).
* Bodies: a few base bodies (height / build) sharing the skeleton; clothing meshes per body type; colours and
  patterns as parameters.
* Sharing: a golfer is a small numeric description (base body id, clothing ids, colours, face texture id/hash), so it
  can travel through Touch Share like a hole.
