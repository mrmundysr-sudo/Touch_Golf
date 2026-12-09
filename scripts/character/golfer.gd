class_name TGGolfer
extends Node3D
## Placeholder golfer on the reusable character architecture (docs/CHARACTERS.md).
##
## * Joints use Godot's SkeletonProfileHumanoid bone names (Hips, Spine, Chest, Neck, Head, LeftUpperArm, ...), so
##   AI-made characters and motion imported later retarget onto the same animation library.
## * Look comes from slots: body, head (face texture for Touch Character Studio portraits), clothing (shirt, trousers,
##   cap) and club. Swapping a body, face or outfit never touches gameplay or animation code.
## * Animation is independent of the physics: the game calls address()/backswing()/swing(); the swing emits `impact`
##   at the contact frame and the game launches the ball then. A missing or slow character can never change a shot.
##
## Facing: the golfer looks along its local -Z at the ball; the target is to its left (local -X), right-handed.

signal impact
signal swing_finished

const ANIM_LIB := "golf"

var joints := {}            # bone name -> Node3D
var slots := {}             # slot name -> Node3D (body, head, shirt, trousers, cap, club)
var player: AnimationPlayer
var club_kind := "iron"     # wood | iron | wedge | putter
var colors := {"skin": Color(0.93, 0.78, 0.64), "shirt": Color(0.86, 0.36, 0.30), "trousers": Color(0.28, 0.30, 0.38),
	"cap": Color(0.95, 0.93, 0.86), "shoes": Color(0.25, 0.22, 0.2)}
var _club_node: Node3D
var _club_len := 1.0
var _state := "idle"

# ---------------------------------------------------------------- poses (degrees, local Euler XYZ per joint)
# Hand-authored placeholder key poses; real motion (AI-generated / captured) replaces these 1:1 by bone name.
const POSE_ADDRESS := {
	"Hips": [0, 0, 0], "Spine": [-34, 0, 0], "Chest": [-8, 0, 0], "Neck": [26, 0, 0], "Head": [16, 0, 0],
	"LeftUpperArm": [50, 0, 12], "LeftLowerArm": [2, 0, 0], "LeftHand": [22, 0, 0],
	"RightUpperArm": [52, 0, -9], "RightLowerArm": [10, 0, 0], "RightHand": [20, 0, 0],
	"LeftUpperLeg": [20, 0, 5], "LeftLowerLeg": [-30, 0, 0], "LeftFoot": [10, 0, 0],
	"RightUpperLeg": [20, 0, -5], "RightLowerLeg": [-30, 0, 0], "RightFoot": [10, 0, 0],
}
const POSE_TOP := {
	"Hips": [0, -38, 0], "Spine": [-24, -10, 0], "Chest": [-4, -62, -6], "Neck": [16, 52, 0], "Head": [14, 22, 0],
	"LeftUpperArm": [115, 0, 62], "LeftLowerArm": [4, 0, 0], "LeftHand": [-70, 0, 0],
	"RightUpperArm": [88, 0, 20], "RightLowerArm": [90, 0, 0], "RightHand": [-60, 0, 0],
	"LeftUpperLeg": [12, 0, 10], "LeftLowerLeg": [-32, 0, 0], "LeftFoot": [10, 0, 0],
	"RightUpperLeg": [16, 0, -4], "RightLowerLeg": [-18, 0, 0], "RightFoot": [10, 0, 0],
}
const POSE_IMPACT := {
	"Hips": [0, 26, 0], "Spine": [-32, 4, 0], "Chest": [-8, 8, 0], "Neck": [26, -18, 0], "Head": [16, -10, 0],
	"LeftUpperArm": [52, 0, 16], "LeftLowerArm": [0, 0, 0], "LeftHand": [20, 0, 0],
	"RightUpperArm": [56, 0, -6], "RightLowerArm": [12, 0, 0], "RightHand": [18, 0, 0],
	"LeftUpperLeg": [16, 0, 3], "LeftLowerLeg": [-20, 0, 0], "LeftFoot": [10, 0, 0],
	"RightUpperLeg": [20, 20, -6], "RightLowerLeg": [-36, 0, 0], "RightFoot": [10, 0, 0],
}
const POSE_FINISH := {
	"Hips": [0, 72, 0], "Spine": [-6, 18, 0], "Chest": [0, 48, 8], "Neck": [6, -60, 0], "Head": [4, -30, 0],
	"LeftUpperArm": [120, 0, -10], "LeftLowerArm": [80, 0, 0], "LeftHand": [-40, 0, 0],
	"RightUpperArm": [120, 0, -52], "RightLowerArm": [10, 0, 0], "RightHand": [-60, 0, 0],
	"LeftUpperLeg": [4, 0, 0], "LeftLowerLeg": [-6, 0, 0], "LeftFoot": [10, 0, 0],
	"RightUpperLeg": [10, 40, -6], "RightLowerLeg": [-44, 0, 0], "RightFoot": [40, 0, 0],
}
const POSE_CHEER := {
	"Hips": [0, 0, 0], "Spine": [4, 0, 0], "Chest": [6, 0, 0], "Neck": [10, 0, 0], "Head": [14, 0, 0],
	"LeftUpperArm": [165, 0, 30], "LeftLowerArm": [20, 0, 0], "LeftHand": [0, 0, 0],
	"RightUpperArm": [165, 0, -30], "RightLowerArm": [20, 0, 0], "RightHand": [0, 0, 0],
	"LeftUpperLeg": [0, 0, 6], "LeftLowerLeg": [0, 0, 0], "LeftFoot": [0, 0, 0],
	"RightUpperLeg": [0, 0, -6], "RightLowerLeg": [0, 0, 0], "RightFoot": [0, 0, 0],
}
const POSE_SLUMP := {
	"Hips": [0, 0, 0], "Spine": [-16, 0, 0], "Chest": [-10, 0, 0], "Neck": [-28, 0, 0], "Head": [-18, 0, 0],
	"LeftUpperArm": [150, 0, 70], "LeftLowerArm": [120, 0, 0], "LeftHand": [0, 0, 0],
	"RightUpperArm": [150, 0, -70], "RightLowerArm": [120, 0, 0], "RightHand": [0, 0, 0],
	"LeftUpperLeg": [0, 0, 4], "LeftLowerLeg": [-6, 0, 0], "LeftFoot": [0, 0, 0],
	"RightUpperLeg": [0, 0, -4], "RightLowerLeg": [-6, 0, 0], "RightFoot": [0, 0, 0],
}
const POSE_STAND := {
	"Hips": [0, 0, 0], "Spine": [-2, 0, 0], "Chest": [0, 0, 0], "Neck": [4, 0, 0], "Head": [4, 0, 0],
	"LeftUpperArm": [6, 0, 6], "LeftLowerArm": [12, 0, 0], "LeftHand": [0, 0, 0],
	"RightUpperArm": [20, 0, -8], "RightLowerArm": [30, 0, 0], "RightHand": [0, 0, 0],
	"LeftUpperLeg": [0, 0, 3], "LeftLowerLeg": [0, 0, 0], "LeftFoot": [0, 0, 0],
	"RightUpperLeg": [0, 0, -3], "RightLowerLeg": [0, 0, 0], "RightFoot": [0, 0, 0],
}

func _ready() -> void:
	if joints.is_empty():
		build()

# ---------------------------------------------------------------- construction
func build() -> void:
	_build_skeleton()
	_build_body()
	set_club("iron")
	_build_animations()
	_apply_pose(POSE_ADDRESS)

func _joint(name: String, parent: Node3D, pos: Vector3) -> Node3D:
	var j := Node3D.new()
	j.name = name
	j.position = pos
	parent.add_child(j)
	joints[name] = j
	return j

func _build_skeleton() -> void:
	var hips := _joint("Hips", self, Vector3(0, 0.95, 0))
	var spine := _joint("Spine", hips, Vector3(0, 0.10, 0))
	var chest := _joint("Chest", spine, Vector3(0, 0.20, 0))
	var neck := _joint("Neck", chest, Vector3(0, 0.27, 0))
	_joint("Head", neck, Vector3(0, 0.10, 0))
	for side in ["Left", "Right"]:
		var sx := -1.0 if side == "Left" else 1.0
		var ua := _joint(side + "UpperArm", chest, Vector3(0.20 * sx, 0.23, 0))
		var la := _joint(side + "LowerArm", ua, Vector3(0, -0.29, 0))
		_joint(side + "Hand", la, Vector3(0, -0.26, 0))
		var ul := _joint(side + "UpperLeg", hips, Vector3(0.10 * sx, -0.04, 0))
		var ll := _joint(side + "LowerLeg", ul, Vector3(0, -0.44, 0))
		_joint(side + "Foot", ll, Vector3(0, -0.44, 0))

func _part(slot: String, joint: String, mesh: Mesh, offset: Vector3, col: Color, outline := 0.012) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = offset
	mi.material_override = TGCourseView.toon(col, outline > 0.0, outline)
	joints[joint].add_child(mi)
	if not slots.has(slot):
		slots[slot] = []
	slots[slot].append(mi)
	return mi

static func _capsule(r: float, h: float) -> CapsuleMesh:
	var c := CapsuleMesh.new()
	c.radius = r
	c.height = h
	c.radial_segments = 10
	c.rings = 4
	return c

func _build_body() -> void:
	var sk: Color = colors.skin
	_part("shirt", "Chest", _capsule(0.17, 0.52), Vector3(0, 0.08, 0), colors.shirt)
	_part("shirt", "Spine", _capsule(0.15, 0.30), Vector3(0, 0.02, 0), colors.shirt)
	_part("trousers", "Hips", _capsule(0.16, 0.26), Vector3(0, -0.02, 0), colors.trousers)
	var head := SphereMesh.new()
	head.radius = 0.11
	head.height = 0.25
	_part("head", "Head", head, Vector3(0, 0.08, 0), sk)
	var cap := CylinderMesh.new()
	cap.top_radius = 0.10
	cap.bottom_radius = 0.118
	cap.height = 0.07
	_part("cap", "Head", cap, Vector3(0, 0.17, 0), colors.cap)
	var brim := BoxMesh.new()
	brim.size = Vector3(0.16, 0.012, 0.10)
	_part("cap", "Head", brim, Vector3(0, 0.145, -0.12), colors.cap, 0.006)
	for side in ["Left", "Right"]:
		_part("shirt", side + "UpperArm", _capsule(0.055, 0.32), Vector3(0, -0.14, 0), colors.shirt)
		_part("body", side + "LowerArm", _capsule(0.045, 0.28), Vector3(0, -0.13, 0), sk)
		var hand := SphereMesh.new()
		hand.radius = 0.045
		hand.height = 0.09
		_part("body", side + "Hand", hand, Vector3(0, -0.02, 0), sk, 0.008)
		_part("trousers", side + "UpperLeg", _capsule(0.075, 0.48), Vector3(0, -0.22, 0), colors.trousers)
		_part("trousers", side + "LowerLeg", _capsule(0.06, 0.46), Vector3(0, -0.22, 0), colors.trousers)
		var shoe := BoxMesh.new()
		shoe.size = Vector3(0.10, 0.07, 0.26)
		_part("shoes", side + "Foot", shoe, Vector3(0, -0.02, -0.07), colors.shoes, 0.008)

## Swap the club model (shared shapes; final art replaces these meshes).
func set_club(kind: String) -> void:
	club_kind = kind
	if _club_node:
		_club_node.queue_free()
	_club_node = Node3D.new()
	_club_node.name = "Club"
	joints["LeftHand"].add_child(_club_node)
	_club_len = 0.88 if kind == "putter" else (1.10 if kind == "wood" else 0.98)
	var shaft := CylinderMesh.new()
	shaft.top_radius = 0.011
	shaft.bottom_radius = 0.006
	shaft.height = _club_len
	var smi := MeshInstance3D.new()
	smi.mesh = shaft
	smi.material_override = TGCourseView.toon(Color(0.25, 0.25, 0.27), true, 0.004)
	smi.position = Vector3(0, -_club_len * 0.5 + 0.06, 0)
	_club_node.add_child(smi)
	var head := BoxMesh.new()
	head.size = Vector3(0.10, 0.05, 0.11) if kind == "wood" else (Vector3(0.11, 0.025, 0.03) if kind == "putter" else Vector3(0.08, 0.05, 0.018))
	var hmi := MeshInstance3D.new()
	hmi.mesh = head
	hmi.material_override = TGCourseView.toon(Color(0.55, 0.55, 0.58) if kind != "wood" else Color(0.22, 0.20, 0.2), true, 0.006)
	hmi.position = Vector3(-0.035, -_club_len + 0.07, 0)
	_club_node.add_child(hmi)
	slots["club"] = [_club_node]

## Recolour a clothing / body slot (Touch Character Studio will do this from the player's choices).
func set_slot_color(slot: String, col: Color) -> void:
	for mi in slots.get(slot, []):
		if mi is MeshInstance3D:
			(mi as MeshInstance3D).material_override.set_shader_parameter("albedo", col)

# ---------------------------------------------------------------- animations (built in code into one library)
func _track_pose(anim: Animation, t: float, pose: Dictionary) -> void:
	for jn in pose:
		var path := NodePath("%s:rotation" % str(get_path_to(joints[jn])))
		var ti := anim.find_track(path, Animation.TYPE_VALUE)
		if ti < 0:
			ti = anim.add_track(Animation.TYPE_VALUE)
			anim.track_set_path(ti, path)
			anim.track_set_interpolation_type(ti, Animation.INTERPOLATION_CUBIC)
		var r: Array = pose[jn]
		anim.track_insert_key(ti, t, Vector3(deg_to_rad(r[0]), deg_to_rad(r[1]), deg_to_rad(r[2])))

func _make(name: String, keys: Array, length: float, loop := false) -> Animation:
	var a := Animation.new()
	a.length = length
	a.loop_mode = Animation.LOOP_LINEAR if loop else Animation.LOOP_NONE
	for k in keys:
		_track_pose(a, k[0], k[1])
	return a

static func _blend(a: Dictionary, b: Dictionary, t: float) -> Dictionary:
	var out := {}
	for k in a:
		var ra: Array = a[k]
		var rb: Array = b.get(k, ra)
		out[k] = [lerpf(ra[0], rb[0], t), lerpf(ra[1], rb[1], t), lerpf(ra[2], rb[2], t)]
	return out

func _build_animations() -> void:
	player = AnimationPlayer.new()
	player.name = "AnimationPlayer"
	add_child(player)
	var lib := AnimationLibrary.new()
	var breathe := _blend(POSE_ADDRESS, POSE_STAND, 0.06)
	lib.add_animation("address", _make("address", [[0.0, POSE_ADDRESS], [1.2, breathe], [2.4, POSE_ADDRESS]], 2.4, true))
	lib.add_animation("backswing", _make("backswing", [[0.0, POSE_ADDRESS], [0.5, _blend(POSE_ADDRESS, POSE_TOP, 0.55)], [1.0, POSE_TOP]], 1.0))
	# downswing + follow-through: impact at 0.22 s
	var sw := _make("downswing", [[0.0, POSE_TOP], [0.22, POSE_IMPACT], [0.55, _blend(POSE_IMPACT, POSE_FINISH, 0.75)], [0.9, POSE_FINISH]], 1.6)
	var mt := sw.add_track(Animation.TYPE_METHOD)
	sw.track_set_path(mt, NodePath("."))
	sw.track_insert_key(mt, 0.22, {"method": "_emit_impact", "args": []})
	sw.track_insert_key(mt, 1.5, {"method": "_emit_finished", "args": []})
	lib.add_animation("downswing", sw)
	# putting: shoulders rock, no turn
	var putt_back := _blend(POSE_ADDRESS, {"Chest": [-6, -6, 0], "LeftUpperArm": [44, 0, 14], "RightUpperArm": [46, 0, -9]}, 1.0)
	putt_back = _merge(POSE_ADDRESS, putt_back)
	var putt_thru := _merge(POSE_ADDRESS, {"Chest": [-6, 8, 0], "LeftUpperArm": [58, 0, 14], "RightUpperArm": [60, 0, -9]})
	lib.add_animation("putt_back", _make("putt_back", [[0.0, POSE_ADDRESS], [1.0, putt_back]], 1.0))
	var pt := _make("putt_through", [[0.0, putt_back], [0.25, POSE_ADDRESS], [0.6, putt_thru], [1.2, putt_thru]], 1.4)
	var pm := pt.add_track(Animation.TYPE_METHOD)
	pt.track_set_path(pm, NodePath("."))
	pt.track_insert_key(pm, 0.25, {"method": "_emit_impact", "args": []})
	pt.track_insert_key(pm, 1.3, {"method": "_emit_finished", "args": []})
	lib.add_animation("putt_through", pt)
	lib.add_animation("watch", _make("watch", [[0.0, POSE_FINISH], [1.0, _blend(POSE_FINISH, POSE_STAND, 0.4)], [2.0, POSE_FINISH]], 2.0, true))
	var cheer_low := _blend(POSE_CHEER, POSE_STAND, 0.5)
	lib.add_animation("celebrate", _make("celebrate", [[0.0, POSE_STAND], [0.3, POSE_CHEER], [0.6, cheer_low], [0.9, POSE_CHEER], [1.2, cheer_low], [1.5, POSE_CHEER]], 1.8, true))
	lib.add_animation("frustrated", _make("frustrated", [[0.0, POSE_STAND], [0.4, POSE_SLUMP], [1.4, _blend(POSE_SLUMP, POSE_STAND, 0.2)], [2.2, POSE_SLUMP]], 2.4, true))
	var walk_a := _merge(POSE_STAND, {"LeftUpperLeg": [28, 0, 3], "RightUpperLeg": [-24, 0, -3], "RightLowerLeg": [20, 0, 0], "LeftUpperArm": [-20, 0, 6], "RightUpperArm": [24, 0, -8]})
	var walk_b := _merge(POSE_STAND, {"LeftUpperLeg": [-24, 0, 3], "LeftLowerLeg": [20, 0, 0], "RightUpperLeg": [28, 0, -3], "LeftUpperArm": [24, 0, 6], "RightUpperArm": [-20, 0, -8]})
	lib.add_animation("walk", _make("walk", [[0.0, walk_a], [0.45, walk_b], [0.9, walk_a]], 0.9, true))
	lib.add_animation("stand", _make("stand", [[0.0, POSE_STAND], [2.0, _blend(POSE_STAND, POSE_ADDRESS, 0.05)], [4.0, POSE_STAND]], 4.0, true))
	player.add_animation_library(ANIM_LIB, lib)

static func _merge(base: Dictionary, over: Dictionary) -> Dictionary:
	var out := base.duplicate(true)
	for k in over:
		out[k] = over[k]
	return out

func _apply_pose(p: Dictionary) -> void:
	for jn in p:
		var r: Array = p[jn]
		(joints[jn] as Node3D).rotation = Vector3(deg_to_rad(r[0]), deg_to_rad(r[1]), deg_to_rad(r[2]))

func _emit_impact() -> void:
	impact.emit()

func _emit_finished() -> void:
	swing_finished.emit()

# ---------------------------------------------------------------- game-facing API
func address(kind: String) -> void:
	if kind != club_kind:
		set_club(kind)
	_state = "address"
	player.play(ANIM_LIB + "/address", 0.25)

## Scrub the backswing to match the player's power (0..1.1).
func backswing(power: float) -> void:
	var anim := "putt_back" if club_kind == "putter" else "backswing"
	if player.current_animation != ANIM_LIB + "/" + anim:
		player.play(ANIM_LIB + "/" + anim, 0.08)
		player.pause()
	player.seek(clampf(power, 0.0, 1.0) * 1.0, true)
	_state = "backswing"

func swing() -> void:
	_state = "swing"
	var anim := "putt_through" if club_kind == "putter" else "downswing"
	player.play(ANIM_LIB + "/" + anim, 0.04, 1.0)

func watch() -> void:
	if club_kind != "putter":
		player.play(ANIM_LIB + "/watch", 0.5)

func celebrate() -> void:
	player.play(ANIM_LIB + "/celebrate", 0.3)

func frustrated() -> void:
	player.play(ANIM_LIB + "/frustrated", 0.3)

func walk() -> void:
	player.play(ANIM_LIB + "/walk", 0.2)

func stand() -> void:
	player.play(ANIM_LIB + "/stand", 0.3)

## Place the golfer to address a ball at `ball` for a shot towards `target_dir` (horizontal unit vector).
func place_at(ball: Vector3, target_dir: Vector3, ground_h: float) -> void:
	var fwd := Vector3(target_dir.x, 0, target_dir.z).normalized()
	var right := fwd.cross(Vector3.UP).normalized()
	var stance := 0.62 if club_kind == "putter" else (1.02 if club_kind == "wood" else 0.92)
	global_position = Vector3(ball.x, ground_h, ball.z) - right * stance + fwd * 0.05
	# face the ball: local -Z towards +right (target on the golfer's left)
	look_at(global_position + right, Vector3.UP)
