class_name TGCharacter2D
extends Node2D
## A character on the shared humanoid2d skeleton (docs/CHARACTER_STANDARD.md): a Skeleton2D with Bone2D nodes and the
## character's illustrated body parts (Sprite2D) attached to the bones. Knows nothing about golf: TGPoseSolver2D poses
## it from animation data; a prop (club) can be attached.
##
## Formats: "touch-character2d/2" (views, expressions, separate hands / feet) and "touch-character2d/1" (front-only
## parts, forearm includes the hand, shin includes the foot) - both load; v1 is read as front-only v2.
## Coordinates: pixels of the character's art, origin = hip centre in the rest pose, y down.

const BONES := {
	# bone: [parent, joint it starts at, joint it points to]
	"hips": ["", "hip_c", "crotch"],
	"torso": ["hips", "hip_c", "shoulder_c"],
	"head": ["torso", "neck", "head_top"],
	"upper_arm_l": ["torso", "shoulder_l", "elbow_l"],
	"forearm_l": ["upper_arm_l", "elbow_l", "wrist_l"],
	"hand_l": ["forearm_l", "wrist_l", "grip_l"],
	"upper_arm_r": ["torso", "shoulder_r", "elbow_r"],
	"forearm_r": ["upper_arm_r", "elbow_r", "wrist_r"],
	"hand_r": ["forearm_r", "wrist_r", "grip_r"],
	"thigh_l": ["hips", "hip_l", "knee_l"],
	"shin_l": ["thigh_l", "knee_l", "ankle_l"],
	"foot_l": ["shin_l", "ankle_l", "toe_l"],
	"thigh_r": ["hips", "hip_r", "knee_r"],
	"shin_r": ["thigh_r", "knee_r", "ankle_r"],
	"foot_r": ["shin_r", "ankle_r", "toe_r"],
}
const PART_FOR_BONE := {"hips": "pelvis", "torso": "torso", "head": "head", "upper_arm_l": "upper_arm_l", "forearm_l": "forearm_l",
	"hand_l": "hand_l", "upper_arm_r": "upper_arm_r", "forearm_r": "forearm_r", "hand_r": "hand_r", "thigh_l": "thigh_l",
	"shin_l": "shin_l", "foot_l": "foot_l", "thigh_r": "thigh_r", "shin_r": "shin_r", "foot_r": "foot_r"}
const VIEWS := ["front", "three_quarter", "side"]

var id := ""
var display_name := ""
var format_version := 1
var joints := {}            # rest joints (px, relative to the hip centre)
var px_per_m := 270.0
var skeleton: Skeleton2D
var bones := {}             # name -> Bone2D
var holders := {}           # part name -> Node2D aligned with the bone (scaling / mirroring happens here)
var view_sprites := {}      # part name -> {view: Sprite2D}
var part_rest_angle := {}   # part -> {view: angle of pivot->tip in that texture (rad)}
var has_part := {}          # part name -> bool
var base_z := {}            # part -> draw order from the asset
var view_data := {}         # part -> {view: the asset entry (texture, pivot, tip, z and optional extras)}
var current_view := {}      # part -> view shown
var expressions := {}       # name -> {texture, pivot, tip} (front head)
var expression := "neutral"
var prop: Sprite2D
var prop_info := {}
var prop_paths := {}        # prop name -> json path ("club", "driver", "iron", "wedge", "putter"...)
var prop_name := ""
var _dir := ""
var _flip := {}             # part -> mirrored

## Load "res://.../<id>/character.json" (v1 or v2).
func load_character(path: String) -> bool:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("character not found: " + path)
		return false
	var d: Dictionary = JSON.parse_string(f.get_as_text())
	var fmt := str(d.get("format", ""))
	if fmt not in ["touch-character2d/1", "touch-character2d/2"] or str(d.get("skeleton", "")) != "humanoid2d/1":
		push_error("unsupported character asset: " + path)
		return false
	format_version = 2 if fmt.ends_with("/2") else 1
	_dir = path.get_base_dir()
	id = d.id
	display_name = d.name
	px_per_m = float(d.pixels_per_metre)
	for k in d.joints:
		joints[k] = Vector2(d.joints[k][0], d.joints[k][1])
	_v1_joint_aliases()
	_build(_normalise_parts(d.parts))
	if d.has("expressions"):
		for e in d.expressions:
			expressions[e] = d.expressions[e]
	for k in d.get("props", {}):
		prop_paths[k] = _dir.path_join(str(d.props[k]))
	var club = d.get("club", d.get("props", {}).get("club", ""))
	if str(club) != "":
		prop_paths["club"] = _dir.path_join(str(club))
		_load_prop(prop_paths["club"])
		prop_name = "club"
	return true

## v1 had no wrists / grips / toes / crotch: the forearm ran to the hand, the shin to the ankle.
func _v1_joint_aliases() -> void:
	for s in ["l", "r"]:
		if not joints.has("wrist_" + s) and joints.has("hand_" + s):
			joints["wrist_" + s] = joints["hand_" + s]
			joints["grip_" + s] = joints["hand_" + s] + (joints["hand_" + s] - joints["elbow_" + s]).normalized()
		if not joints.has("toe_" + s) and joints.has("ankle_" + s):
			joints["toe_" + s] = joints.get("sole_" + s, joints["ankle_" + s] + Vector2(0, 20))
	if not joints.has("crotch"):
		joints["crotch"] = Vector2(0, joints["knee_l"].y * 0.35)

## v1: {part: {texture, pivot, tip, z}}  ->  v2: {part: {views: {front: {...}}}}
static func _normalise_parts(parts: Dictionary) -> Dictionary:
	var out := {}
	for p in parts:
		var e: Dictionary = parts[p]
		out[p] = e if e.has("views") else {"views": {"front": e}}
	return out

func J(n: String) -> Vector2:
	return joints[n]

func bone_length(b: String) -> float:
	return J(BONES[b][1]).distance_to(J(BONES[b][2]))

func leg_length() -> float:
	return (bone_length("thigh_l") + bone_length("shin_l") + bone_length("thigh_r") + bone_length("shin_r")) * 0.5

## Whether this character has a separately drawn part (v2 hands / feet); otherwise forearm / shin include them.
func separate(part: String) -> bool:
	return has_part.get(part, false)

func _build(parts: Dictionary) -> void:
	skeleton = Skeleton2D.new()
	skeleton.name = "Skeleton2D"
	add_child(skeleton)
	for b in BONES:
		var bone := Bone2D.new()
		bone.name = b
		bone.rest = Transform2D.IDENTITY
		bone.set_autocalculate_length_and_angle(false)
		bone.set_length(maxf(bone_length(b), 1.0))
		bones[b] = bone
	for b in BONES:
		var parent: String = BONES[b][0]
		(bones[parent] if parent != "" else skeleton).add_child(bones[b])
	for b in BONES:
		var pn: String = PART_FOR_BONE[b]
		var holder := Node2D.new()
		holder.name = "holder_" + pn
		bones[b].add_child(holder)
		holders[pn] = holder
		view_sprites[pn] = {}
		view_data[pn] = {}
		part_rest_angle[pn] = {}
		has_part[pn] = parts.has(pn)
		if not parts.has(pn):
			continue
		for v in parts[pn].views:
			var e: Dictionary = parts[pn].views[v]
			view_data[pn][v] = e
			var spr := _make_sprite(e, pn + "_" + v)
			holder.add_child(spr)
			view_sprites[pn][v] = spr
			part_rest_angle[pn][v] = (Vector2(e.tip[0], e.tip[1]) - Vector2(e.pivot[0], e.pivot[1])).angle()
			spr.rotation = -part_rest_angle[pn][v]
			spr.visible = v == "front"
			base_z[pn] = int(e.z)
		current_view[pn] = "front"

func _make_sprite(e: Dictionary, n: String) -> Sprite2D:
	var spr := Sprite2D.new()
	spr.name = n
	spr.texture = load(_dir.path_join(str(e.texture)))
	spr.centered = false
	spr.offset = -Vector2(e.pivot[0], e.pivot[1])        # bone origin = the part's joint
	spr.z_index = int(e.z)
	spr.z_as_relative = false
	return spr

## Show a part from `view` (front / three_quarter / side), mirrored if `mirror` (views are drawn facing the target,
## i.e. screen right in the face-on swing view). Falls back to the nearest available view.
func is_mirrored(part: String) -> bool:
	return _flip.get(part, false)

func set_view(part: String, view: String, mirror: bool) -> void:
	var sprs: Dictionary = view_sprites.get(part, {})
	if sprs.is_empty():
		return
	var v := view
	if not sprs.has(v):
		v = "three_quarter" if view == "side" and sprs.has("three_quarter") else "front"
	if not sprs.has(v):
		return
	for k in sprs:
		(sprs[k] as Sprite2D).visible = k == v
	current_view[part] = v
	_flip[part] = mirror and v != "front"

## Draw a part at another depth (e.g. the far arm behind the torso in a turned view); z < 0 restores the asset's.
func set_part_z(part: String, z: int) -> void:
	var zz: int = base_z.get(part, 0) if z < 0 else z
	for v in view_sprites.get(part, {}):
		(view_sprites[part][v] as Sprite2D).z_index = zz

## Swap the front head drawing for an expression (neutral / focused / happy / cheering / disappointed / surprised).
func set_expression(name: String) -> void:
	if not expressions.has(name) or not view_sprites.get("head", {}).has("front"):
		return
	var e: Dictionary = expressions[name]
	var spr: Sprite2D = view_sprites.head.front
	spr.texture = load(_dir.path_join(str(e.texture)))
	spr.offset = -Vector2(e.pivot[0], e.pivot[1])
	part_rest_angle.head.front = (Vector2(e.tip[0], e.tip[1]) - Vector2(e.pivot[0], e.pivot[1])).angle()
	spr.rotation = -part_rest_angle.head.front
	expression = name

## Place a bone by its start point (character space) and direction. `along` stretches the part along the bone
## (foreshortening), `across` squashes it across the bone (body turn). Mirroring flips across the bone axis.
func set_bone(b: String, start: Vector2, angle_rad: float, across := 1.0, along := 1.0) -> void:
	var bone: Bone2D = bones[b]
	bone.position = _to_parent_local(bone, start)
	bone.rotation = angle_rad - _parent_angle(bone)
	var pn: String = PART_FOR_BONE[b]
	var holder: Node2D = holders[pn]
	holder.scale = Vector2(along, across * (-1.0 if _flip.get(pn, false) else 1.0))

func _parent_angle(bone: Node2D) -> float:
	var p := bone.get_parent()
	return (p as Bone2D).rotation + _parent_angle(p) if p is Bone2D else 0.0

func _chain_xf(bone: Node2D) -> Transform2D:
	var chain: Array = []
	var n: Node = bone
	while n is Bone2D:
		chain.push_front(n)
		n = n.get_parent()
	var xf := Transform2D.IDENTITY
	for x in chain:
		xf = xf * (x as Node2D).transform
	return xf

func _to_parent_local(bone: Node2D, pt: Vector2) -> Vector2:
	var p := bone.get_parent()
	if not (p is Bone2D):
		return pt
	return _chain_xf(p).affine_inverse() * pt

## Where a part's drawn tip (next joint) currently is, in character space - used to verify constraints.
func part_end(part: String) -> Vector2:
	var b: String = ""
	for k in PART_FOR_BONE:
		if PART_FOR_BONE[k] == part:
			b = k
	var holder: Node2D = holders[part]
	return (_chain_xf(bones[b]) * holder.transform) * Vector2(bone_length(b), 0)

## Switch the held prop (e.g. "driver", "putter") if the character lists it; returns whether it changed.
func use_prop(name: String) -> bool:
	if name == prop_name or not prop_paths.has(name):
		return false
	_load_prop(prop_paths[name])
	prop_name = name
	return true

func _load_prop(json_path: String) -> void:
	var f := FileAccess.open(json_path, FileAccess.READ)
	if f == null:
		return
	prop_info = JSON.parse_string(f.get_as_text())
	if prop == null:
		prop = Sprite2D.new()
		prop.name = "prop_club"
		add_child(prop)
	prop.texture = load(json_path.get_base_dir().path_join(str(prop_info.texture)))
	prop.centered = false
	var pivot := Vector2(prop_info.pivot[0], prop_info.pivot[1])
	var tip := Vector2(prop_info.tip[0], prop_info.tip[1])
	prop.offset = -pivot
	# real club length (default a 7-iron, 0.95 m) in this character's pixels; art may be drawn at any scale
	var length_m := float(prop_info.get("length_m", 0.95))
	var s := (length_m * px_per_m) / maxf(pivot.distance_to(tip), 1.0)
	prop.scale = Vector2(s, s)
	prop.z_index = int(prop_info.get("z", 6))
	prop.z_as_relative = false
	# the art may be drawn in any direction (standard: shaft vertical, grip at the top): pivot -> tip becomes +x
	prop.set_meta("rest_angle", (tip - pivot).angle())

func prop_length() -> float:
	if prop == null:
		return 0.0
	var pivot := Vector2(prop_info.pivot[0], prop_info.pivot[1])
	var tip := Vector2(prop_info.tip[0], prop_info.tip[1])
	return pivot.distance_to(tip) * prop.scale.x

func set_prop(grip: Vector2, angle_rad: float) -> void:
	if prop == null:
		return
	prop.position = grip
	prop.rotation = angle_rad - float(prop.get_meta("rest_angle", 0.0))
