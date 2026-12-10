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
const OVERLAY_SHADER := preload("res://shaders/character_overlay.gdshader")
const OVERLAY_MAX_DIST := 9.0      # metres: beyond this (camera following the ball) the overlay hides
const MOTION := "res://assets/motion/full_swing.json"
const VIEW_M := Vector2(4.225, 3.674)   # the area the card shows, metres
const RENDER_PPM := 360.0              # render resolution cap: large (v2, 1600 px) characters are drawn scaled down
const GROUND_MARGIN_M := 0.154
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
## The character is shown as a 2D overlay placed exactly over its 3D card (crisp, anti-aliased, not re-inked by the
## paper post pass); the card itself only casts the shadow. TG_CARD_OVERLAY=0 shows the card instead.
var use_overlay := OS.get_environment("TG_CARD_OVERLAY") != "0"
var overlay_layer: CanvasLayer
var overlay: TextureRect
var origin := Vector2.ZERO       # rig hip-centre (address) in character pixels
var render_scale := 1.0          # character pixels -> viewport pixels
var VP := Vector2i(1150, 1000)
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
	character = TGCharacter2D.new()
	var path := character_id if character_id.begins_with("res://") else "res://assets/characters2d/%s/character.json" % character_id
	var probe := FileAccess.get_file_as_string(path)
	var ppm := float((JSON.parse_string(probe) as Dictionary).get("pixels_per_metre", 272.22)) if probe != "" else 272.22
	render_scale = minf(1.0, RENDER_PPM / ppm)
	var rppm := ppm * render_scale
	VP = Vector2i(roundi(VIEW_M.x * rppm), roundi(VIEW_M.y * rppm))
	viewport = SubViewport.new()
	viewport.size = VP
	viewport.transparent_bg = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport.disable_3d = true
	add_child(viewport)
	viewport.add_child(character)
	character.scale = Vector2(render_scale, render_scale)
	character.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	character.load_character(path)
	# place the rig: feet on the ground line; the club head at address on the card's centre (= the 3D ball)
	var vp_c := Vector2(VP) / render_scale          # viewport size in character pixels
	var margin := GROUND_MARGIN_M * character.px_per_m
	origin = Vector2(vp_c.x * 0.5, vp_c.y - margin - character.J("sole_l").y)
	frame = motion.marker("address")
	_target = frame
	_center_on_club()
	character.set_expression("neutral")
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
	card.scale = Vector3(VP.x / rppm, VP.y / rppm, 1.0)
	card.position = Vector3(0, -GROUND_MARGIN_M, 0)
	card.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(card)
	if use_overlay:
		card.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		overlay_layer = CanvasLayer.new()
		overlay_layer.layer = -1          # above the paper post pass (-2), below the HUD
		overlay = TextureRect.new()
		overlay.texture = viewport.get_texture()
		overlay.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		overlay.stretch_mode = TextureRect.STRETCH_SCALE
		overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
		overlay.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		var om := ShaderMaterial.new()
		om.shader = OVERLAY_SHADER
		overlay.material = om
		overlay_layer.add_child(overlay)
		add_child(overlay_layer)

## Shift the rig so the club head at address is on the card's centre (= the 3D ball); again after a club change.
func _center_on_club() -> void:
	solver.apply(character, motion.sample(motion.marker("address")), origin)
	origin.x += (Vector2(VP) / render_scale).x * 0.5 - solver.stats.club_tip.x

func _pose() -> void:
	solver.apply(character, motion.sample(frame), origin)

## Place the overlay over the card's on-screen rectangle (the card turns to face the camera about the vertical axis).
func _place_overlay() -> void:
	var cam := get_viewport().get_camera_3d()
	var show := is_visible_in_tree() and cam != null
	if show:
		var base := card.global_position
		show = not cam.is_position_behind(base) and cam.global_position.distance_to(base) < OVERLAY_MAX_DIST
		if show:
			var to_cam := cam.global_position - base
			to_cam.y = 0.0
			var right := Vector3.UP.cross(to_cam.normalized() + Vector3(1e-4, 0, 0)).normalized()
			var w := card.scale.x
			var h := card.scale.y
			var bl := cam.unproject_position(base - right * w * 0.5)
			var br := cam.unproject_position(base + right * w * 0.5)
			var tc := cam.unproject_position(base + Vector3.UP * h)
			var bc := (bl + br) * 0.5
			var sw := bl.distance_to(br)
			var sh := bc.distance_to(tc)
			# the overlay lives in the canvas (stretch) space; unproject gives viewport pixels of the same space
			overlay.position = Vector2(bc.x - sw * 0.5, tc.y)
			overlay.size = Vector2(sw, sh)
	overlay.visible = show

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
	if overlay:
		_place_overlay()

# ---------------------------------------------------------------- API shared with TGGolfer / TGDrawnGolfer
const PROP_FOR_KIND := {"wood": "driver", "driver": "driver", "iron": "iron", "chip": "wedge", "wedge": "wedge",
	"putter": "putter"}

func set_club(kind: String) -> void:
	club_kind = kind
	if character and character.use_prop(PROP_FOR_KIND.get(kind, "iron")) and viewport:
		_center_on_club()

func address(kind: String) -> void:
	set_club(kind)
	character.set_expression("focused")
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

const REACTION_EXPRESSION := {"thinking": "focused", "holed": "cheering", "great": "happy", "good": "happy",
	"bad": "disappointed", "surprised": "surprised", "meh": "neutral"}

## Show the expression for a game reaction (no-op for characters without expression heads).
func react(kind: String) -> void:
	character.set_expression(REACTION_EXPRESSION.get(kind, "neutral"))

func watch() -> void:
	character.set_expression("neutral")

func celebrate() -> void:
	character.set_expression("cheering" if character.expressions.has("cheering") else "happy")

func frustrated() -> void:
	character.set_expression("disappointed")

func walk() -> void:
	character.set_expression("neutral")

func stand() -> void:
	character.set_expression("neutral")

## The card stands just behind the ball, centred on it (the rig is shifted so its club head is at the centre).
func place_at(ball: Vector3, target_dir: Vector3, ground_h: float) -> void:
	var fwd := Vector3(target_dir.x, 0, target_dir.z).normalized()
	var right := fwd.cross(Vector3.UP).normalized()
	global_position = Vector3(ball.x, ground_h, ball.z) - right * 0.08
