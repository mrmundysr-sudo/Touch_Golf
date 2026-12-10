class_name TGRigGolfer
extends Node3D
## Golfer built on the reusable 2D skeletal system (scripts/character/rig2d): a TGCharacter2D posed by a
## TGPoseSolver2D from TGMotion2D data, rendered into an off-screen SubViewport and shown on a camera-facing card in
## the 3D course, seen face-on during the swing. Same game-facing API as TGDrawnGolfer / TGGolfer.
##
## Independence: the character asset (art), the motion file (animation) and this golf wrapper (mechanics: power ->
## backswing, swing speed, impact event) are separate; swapping `character_id` changes only the art.

signal impact
signal swing_finished

const SHADER := preload("res://shaders/drawn_character.gdshader")
const MOTION := "res://assets/motion/full_swing.json"
const VP := Vector2i(1150, 1000)
const GROUND_MARGIN := 42.0
const BACKSWING_FOLLOW := 14.0     # how quickly the pose follows the player's pull
const DOWNSWING_SPEED := 3.4       # x the reference's timing (it is recorded slowly)
const FOLLOW_SPEED := 2.2

var character_id := "matthew"
var club_kind := "iron"
var character: TGCharacter2D
var motion: TGMotion2D
var solver := TGPoseSolver2D.new()
var viewport: SubViewport
var card: MeshInstance3D
var origin := Vector2.ZERO       # rig hip-centre (address) in viewport pixels
var frame := 0.0
var _target := 0.0
var _playing := false
var _impact_sent := false
var _top_limit := 100.0
var _end := 184.0

func _init(char_id := "matthew") -> void:
	character_id = char_id

func display_name() -> String:
	return character.display_name if character else character_id

func _ready() -> void:
	motion = TGMotion2D.load_file(MOTION)
	viewport = SubViewport.new()
	viewport.size = VP
	viewport.transparent_bg = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport.disable_3d = true
	add_child(viewport)
	character = TGCharacter2D.new()
	viewport.add_child(character)
	character.load_character("res://assets/characters2d/%s/character.json" % character_id)
	# place the rig: feet on the ground line; the club head at address on the card's centre (= the 3D ball)
	origin = Vector2(VP.x * 0.5, VP.y - GROUND_MARGIN - character.J("sole_l").y)
	frame = motion.marker("address")
	_target = frame
	solver.apply(character, motion.sample(frame), origin)
	origin.x += VP.x * 0.5 - solver.stats.club_tip.x
	_pose()
	card = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(1, 1)
	q.center_offset = Vector3(0, 0.5, 0)
	card.mesh = q
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	mat.set_shader_parameter("frame_tex", viewport.get_texture())
	mat.set_shader_parameter("recolor", false)
	card.material_override = mat
	var ppm := character.px_per_m
	card.scale = Vector3(VP.x / ppm, VP.y / ppm, 1.0)
	card.position = Vector3(0, -GROUND_MARGIN / ppm, 0)
	card.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(card)

func _pose() -> void:
	solver.apply(character, motion.sample(frame), origin)

func _process(delta: float) -> void:
	var m := motion
	if _playing:
		var imp := m.marker("impact")
		var spd := DOWNSWING_SPEED if frame < imp else FOLLOW_SPEED
		if frame < _top_limit:
			spd = DOWNSWING_SPEED * 1.6      # finish winding up quickly before coming down
		frame += m.fps * spd * delta
		if not _impact_sent and frame >= imp:
			_impact_sent = true
			impact.emit()
		if frame >= _end:
			frame = _end
			_playing = false
			swing_finished.emit()
	else:
		frame = lerpf(frame, _target, 1.0 - exp(-BACKSWING_FOLLOW * delta))
	_pose()

# ---------------------------------------------------------------- API shared with TGGolfer / TGDrawnGolfer
func set_club(kind: String) -> void:
	club_kind = kind

func address(kind: String) -> void:
	club_kind = kind
	_playing = false
	_target = motion.marker("address")
	frame = _target
	# shorter strokes reuse the same swing with a shorter backswing (one animation in this proof of concept)
	var top := motion.marker("top")
	var take := motion.marker("takeaway")
	_top_limit = top if kind not in ["putter", "chip"] else (lerpf(take, top, 0.22) if kind == "putter" else lerpf(take, top, 0.5))
	# short strokes also hold a short follow-through
	var imp := motion.marker("impact")
	var fin := motion.marker("finish")
	_end = fin if kind not in ["putter", "chip"] else (imp + 6.0 if kind == "putter" else lerpf(imp, fin, 0.3))

func backswing(power: float) -> void:
	_target = lerpf(motion.marker("takeaway"), _top_limit, clampf(power, 0.0, 1.0))

func swing() -> void:
	_playing = true
	_impact_sent = false
	# a short backswing jumps over the top of the reference swing into its downswing
	if frame < _top_limit:
		_top_limit = frame + 2.0
	if frame >= _top_limit - 3.0:
		var top := motion.marker("top")
		var t := (frame - motion.marker("takeaway")) / maxf(top - motion.marker("takeaway"), 1.0)
		frame = lerpf(motion.marker("impact") - 8.0, top, clampf(t, 0.0, 1.0))
		_top_limit = frame

func watch() -> void:
	pass

func celebrate() -> void:
	pass

func frustrated() -> void:
	pass

func walk() -> void:
	pass

func stand() -> void:
	pass

## The card stands just behind the ball, centred on it (the rig is shifted so its club head is at the centre).
func place_at(ball: Vector3, target_dir: Vector3, ground_h: float) -> void:
	var fwd := Vector3(target_dir.x, 0, target_dir.z).normalized()
	var right := fwd.cross(Vector3.UP).normalized()
	global_position = Vector3(ball.x, ground_h, ball.z) - right * 0.08
