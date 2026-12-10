class_name TGMotion2D
extends RefCounted
## Animation data for the shared humanoid2d skeleton ("touch-motion2d/1", docs/CHARACTER_SYSTEM.md).
## Game-agnostic: global screen-space bone angles per frame (degrees, 0 = right, 90 = down), root offset and IK
## targets normalised by leg length, torso / pelvis turn ratios, a prop channel (club) and named markers.
## Any character on the humanoid2d skeleton can play it, whatever its proportions.

const ANGLE_CHANNELS := ["spine", "neck", "upper_arm_l", "forearm_l", "upper_arm_r", "forearm_r", "thigh_l", "shin_l", "thigh_r", "shin_r"]

var name := ""
var fps := 24.0
var frames := 0
var angles := {}         # channel -> PackedFloat32Array
var lengths := {}        # channel -> PackedFloat32Array: on-screen length / full length (foreshortening)
var prop := PackedFloat32Array()
var root: Array = []      # [x, y] per frame
var hands: Array = []     # [x, y] per frame: where the hands are (both on the prop), normalised like root
var ankle_l: Array = []
var ankle_r: Array = []
var turn_torso := PackedFloat32Array()
var turn_pelvis := PackedFloat32Array()
var yaw_torso := PackedFloat32Array()   # signed body yaw (deg): - = turned away from the target, + = towards it
var yaw_pelvis := PackedFloat32Array()
var markers := {}

static func load_file(path: String) -> TGMotion2D:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("motion not found: " + path)
		return null
	var d: Dictionary = JSON.parse_string(f.get_as_text())
	if str(d.get("format", "")) != "touch-motion2d/1":
		push_error("not a touch-motion2d/1 file: " + path)
		return null
	var m := TGMotion2D.new()
	m.name = path.get_file().get_basename()
	m.fps = float(d.fps)
	m.frames = int(d.frames)
	for ch in ANGLE_CHANNELS:
		m.angles[ch] = PackedFloat32Array(d.angles[ch])
		m.lengths[ch] = PackedFloat32Array(d.get("lengths", {}).get(ch, []))
	m.prop = PackedFloat32Array(d.club)
	m.root = d.root
	m.hands = d.get("hands", [])
	m.ankle_l = d.ankle_l
	m.ankle_r = d.ankle_r
	m.turn_torso = PackedFloat32Array(d.turn_torso)
	m.turn_pelvis = PackedFloat32Array(d.turn_pelvis)
	m.yaw_torso = PackedFloat32Array(d.get("yaw_torso", []))
	m.yaw_pelvis = PackedFloat32Array(d.get("yaw_pelvis", []))
	m.markers = d.markers
	return m

func marker(n: String) -> float:
	return float(markers.get(n, 0))

static func _lerp_arr(a: PackedFloat32Array, f: float) -> float:
	var i := clampi(int(floor(f)), 0, a.size() - 1)
	var j := mini(i + 1, a.size() - 1)
	return lerpf(a[i], a[j], clampf(f - i, 0.0, 1.0))

static func _lerp_v(a: Array, f: float) -> Vector2:
	var i := clampi(int(floor(f)), 0, a.size() - 1)
	var j := mini(i + 1, a.size() - 1)
	var t := clampf(f - i, 0.0, 1.0)
	return Vector2(a[i][0], a[i][1]).lerp(Vector2(a[j][0], a[j][1]), t)

## Pose at a (fractional) frame: {angles: {channel: deg}, prop: deg, root: Vector2, ankle_l, ankle_r, turn_torso, turn_pelvis,
## yaw_torso, yaw_pelvis}
func sample(f: float) -> Dictionary:
	var ang := {}
	var lens := {}
	for ch in ANGLE_CHANNELS:
		ang[ch] = _lerp_arr(angles[ch], f)
		lens[ch] = _lerp_arr(lengths[ch], f) if lengths[ch].size() > 0 else 1.0
	return {"angles": ang, "lengths": lens, "prop": _lerp_arr(prop, f), "root": _lerp_v(root, f), "hands": _lerp_v(hands, f) if not hands.is_empty() else Vector2.ZERO, "ankle_l": _lerp_v(ankle_l, f),
		"ankle_r": _lerp_v(ankle_r, f), "turn_torso": _lerp_arr(turn_torso, f), "turn_pelvis": _lerp_arr(turn_pelvis, f),
		"yaw_torso": _lerp_arr(yaw_torso, f) if yaw_torso.size() > 0 else 0.0, "yaw_pelvis": _lerp_arr(yaw_pelvis, f) if yaw_pelvis.size() > 0 else 0.0}

## Blend two poses (angles take the short way round).
static func blend(a: Dictionary, b: Dictionary, t: float) -> Dictionary:
	var ang := {}
	var lens := {}
	for ch in a.angles:
		ang[ch] = a.angles[ch] + wrapf(b.angles[ch] - a.angles[ch], -180.0, 180.0) * t
		lens[ch] = lerpf(a.lengths[ch], b.lengths[ch], t)
	return {"angles": ang, "lengths": lens, "prop": lerpf(a.prop, b.prop, t), "root": a.root.lerp(b.root, t), "hands": a.hands.lerp(b.hands, t), "ankle_l": a.ankle_l.lerp(b.ankle_l, t),
		"ankle_r": a.ankle_r.lerp(b.ankle_r, t), "turn_torso": lerpf(a.turn_torso, b.turn_torso, t), "turn_pelvis": lerpf(a.turn_pelvis, b.turn_pelvis, t),
		"yaw_torso": lerpf(a.get("yaw_torso", 0.0), b.get("yaw_torso", 0.0), t), "yaw_pelvis": lerpf(a.get("yaw_pelvis", 0.0), b.get("yaw_pelvis", 0.0), t)}
