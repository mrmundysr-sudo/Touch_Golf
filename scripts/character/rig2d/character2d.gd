class_name TGCharacter2D
extends Node2D
## A character on the shared humanoid2d skeleton, built from a "touch-character2d/1" asset (docs/CHARACTER_SYSTEM.md):
## a Skeleton2D with Bone2D nodes, and the character's illustrated body parts (Sprite2D) attached to the bones.
## Knows nothing about golf: TGPoseSolver2D poses it from animation data; a prop (club) can be attached.
##
## Coordinates: pixels of the character's art, origin = hip centre in the rest pose, y down.

const BONES := {
	# bone: [parent, joint it starts at, joint it points to]
	"hips": ["", "hip_c", "shoulder_c"],
	"torso": ["hips", "hip_c", "shoulder_c"],
	"head": ["torso", "neck", "head_top"],
	"upper_arm_l": ["torso", "shoulder_l", "elbow_l"],
	"forearm_l": ["upper_arm_l", "elbow_l", "hand_l"],
	"upper_arm_r": ["torso", "shoulder_r", "elbow_r"],
	"forearm_r": ["upper_arm_r", "elbow_r", "hand_r"],
	"thigh_l": ["hips", "hip_l", "knee_l"],
	"shin_l": ["thigh_l", "knee_l", "ankle_l"],
	"thigh_r": ["hips", "hip_r", "knee_r"],
	"shin_r": ["thigh_r", "knee_r", "ankle_r"],
}
const PART_FOR_BONE := {"hips": "pelvis", "torso": "torso", "head": "head", "upper_arm_l": "upper_arm_l", "forearm_l": "forearm_l",
	"upper_arm_r": "upper_arm_r", "forearm_r": "forearm_r", "thigh_l": "thigh_l", "shin_l": "shin_l", "thigh_r": "thigh_r", "shin_r": "shin_r"}

var id := ""
var display_name := ""
var joints := {}            # rest joints (px, relative to the hip centre)
var px_per_m := 270.0
var skeleton: Skeleton2D
var bones := {}             # name -> Bone2D
var sprites := {}           # part name -> Sprite2D
var holders := {}           # part name -> Node2D aligned with the bone (scaling happens here)
var part_rest_angle := {}   # part -> angle of pivot->tip in the texture (rad)
var prop: Sprite2D
var prop_info := {}
var _dir := ""

## Load "res://.../<id>/character.json".
func load_character(path: String) -> bool:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("character not found: " + path)
		return false
	var d: Dictionary = JSON.parse_string(f.get_as_text())
	if str(d.get("format", "")) != "touch-character2d/1" or str(d.get("skeleton", "")) != "humanoid2d/1":
		push_error("unsupported character asset: " + path)
		return false
	_dir = path.get_base_dir()
	id = d.id
	display_name = d.name
	px_per_m = float(d.pixels_per_metre)
	for k in d.joints:
		joints[k] = Vector2(d.joints[k][0], d.joints[k][1])
	_build(d.parts)
	if d.has("club"):
		_load_prop(_dir.path_join(str(d.club)))
	return true

func J(n: String) -> Vector2:
	return joints[n]

func bone_length(b: String) -> float:
	return J(BONES[b][1]).distance_to(J(BONES[b][2]))

func leg_length() -> float:
	return (bone_length("thigh_l") + bone_length("shin_l") + bone_length("thigh_r") + bone_length("shin_r")) * 0.5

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
		var p: Dictionary = parts[pn]
		var tex: Texture2D = load(_dir.path_join(str(p.texture)))
		var spr := Sprite2D.new()
		spr.name = "part_" + pn
		spr.texture = tex
		spr.centered = false
		var pivot := Vector2(p.pivot[0], p.pivot[1])
		var tip := Vector2(p.tip[0], p.tip[1])
		spr.offset = -pivot                  # bone origin = the part's joint
		spr.z_index = int(p.z)
		spr.z_as_relative = false
		part_rest_angle[pn] = (tip - pivot).angle()
		# holder: x axis along the bone; the sprite inside is rotated so its drawn pivot->tip lies on that axis
		var holder := Node2D.new()
		holder.name = "holder_" + pn
		bones[b].add_child(holder)
		holder.add_child(spr)
		spr.rotation = -part_rest_angle[pn]
		holders[pn] = holder
		sprites[pn] = spr
	skeleton.set_modification_stack(null)

func _load_prop(json_path: String) -> void:
	var f := FileAccess.open(json_path, FileAccess.READ)
	if f == null:
		return
	prop_info = JSON.parse_string(f.get_as_text())
	prop = Sprite2D.new()
	prop.name = "prop_club"
	prop.texture = load(json_path.get_base_dir().path_join(str(prop_info.texture)))
	prop.centered = false
	var pivot := Vector2(prop_info.pivot[0], prop_info.pivot[1])
	var tip := Vector2(prop_info.tip[0], prop_info.tip[1])
	prop.offset = -pivot
	# real club length (7-iron ~0.95 m) in this character's pixels
	var s := (0.95 * px_per_m) / maxf(pivot.distance_to(tip), 1.0)
	prop.scale = Vector2(s, s)
	prop.z_index = 6
	prop.z_as_relative = false
	add_child(prop)

func prop_length() -> float:
	if prop == null:
		return 0.0
	var pivot := Vector2(prop_info.pivot[0], prop_info.pivot[1])
	var tip := Vector2(prop_info.tip[0], prop_info.tip[1])
	return pivot.distance_to(tip) * prop.scale.x

## Place a bone by its start point (character space) and direction. `along` stretches the part along the bone
## (foreshortening), `across` squashes it across the bone (body turn). Parts are laid along the bone by rotating
## the sprite node, so scaling stays in the bone's frame.
func set_bone(b: String, start: Vector2, angle_rad: float, across := 1.0, along := 1.0) -> void:
	var bone: Bone2D = bones[b]
	bone.position = _to_parent_local(bone, start)
	bone.rotation = angle_rad - _parent_angle(bone)
	var pn: String = PART_FOR_BONE[b]
	var holder: Node2D = holders[pn]
	holder.scale = Vector2(along, across)

func _parent_angle(bone: Node2D) -> float:
	var p := bone.get_parent()
	return (p as Bone2D).rotation + _parent_angle(p) if p is Bone2D else 0.0

func _to_parent_local(bone: Node2D, pt: Vector2) -> Vector2:
	# character space -> parent bone space (bones carry no scale; holders do)
	var p := bone.get_parent()
	var chain: Array = []
	while p is Bone2D:
		chain.push_front(p)
		p = p.get_parent()
	var xf := Transform2D.IDENTITY
	for n in chain:
		xf = xf * (n as Node2D).transform
	return xf.affine_inverse() * pt

## Where a part's drawn tip (next joint / hand) currently is, in character space - used to verify constraints.
func part_end(part: String) -> Vector2:
	var holder: Node2D = holders[part]
	var b: String = ""
	for k in PART_FOR_BONE:
		if PART_FOR_BONE[k] == part:
			b = k
	var bone: Node2D = bones[b]
	var xf := Transform2D.IDENTITY
	var chain: Array = []
	var n: Node = bone
	while n is Bone2D:
		chain.push_front(n)
		n = n.get_parent()
	for x in chain:
		xf = xf * (x as Node2D).transform
	xf = xf * holder.transform
	return xf * Vector2(bone_length(b), 0)

func set_prop(grip: Vector2, angle_rad: float) -> void:
	if prop == null:
		return
	prop.position = grip
	prop.rotation = angle_rad
