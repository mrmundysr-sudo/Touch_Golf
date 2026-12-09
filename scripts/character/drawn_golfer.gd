class_name TGDrawnGolfer
extends Node3D
## Golfer drawn from the studio's sheets (2.5D): a camera-facing card that plays the drawn frame sequences.
## Same game-facing API as TGGolfer (address / backswing / swing / watch / celebrate / frustrated / place_at), so the
## game does not care which one it gets. Physics stays independent: `impact` fires on the template's impact frame.
##
## Reuse: ANIMATION TEMPLATES (frame ranges, impact frame, speed) are separate from CHARACTER SETS (which drawings
## fill a template). A second golfer plugs different drawings - or the same drawings recoloured - into the same
## templates. See docs/CHARACTERS.md.

signal impact
signal swing_finished

const CHAR_JSON := "res://assets/characters/characters.json"
const SHADER := preload("res://shaders/drawn_character.gdshader")
const BODY_HEIGHT := 1.85             # metres from feet to the top of the cap in the address frame

# animation templates: indices into a clip's frames
const TEMPLATES := {
	"full": {"clip": "swing", "back": [0, 1, 2, 3, 4, 5], "down": [6, 7, 8, 9, 10, 11], "impact": 1, "fps": 13.0},
	"chip": {"clip": "swing", "back": [0, 1, 2, 3], "down": [6, 7, 8, 9], "impact": 1, "fps": 11.0},
	"putt": {"clip": "putt", "back": [0, 1, 2, 3], "down": [4, 5, 6, 7], "impact": 1, "fps": 8.0},
}

# character sets: clip name -> [frame set folder, clip id in characters.json]; recolour = hue for the shirt (or -1)
const CHARACTERS := {
	"matthew": {"name": "Matthew", "clips": {"swing": ["matthew", "swing"], "putt": ["matthew", "putt"]}, "chip_clip": "", "recolor": -1.0},
	# second golfer: his own drawn chip; swing / putt are Matthew's drawings with the shirt recoloured offline
	# (tools/art/extract_characters.py) - a provisional stand-in until his own sequences are drawn
	"blue": {"name": "Sam", "clips": {"swing": ["blue", "swing"], "putt": ["blue", "putt"], "own_chip": ["blue", "chip"]},
		"chip_clip": "own_chip", "recolor": -1.0},
}
# reactions (matthew/react_r0_XX, react_r1_XX): what each result shows
const REACTIONS := {"holed": "react_r0_04", "great": "react_r1_00", "good": "react_r0_00", "thinking": "react_r0_02",
	"meh": "react_r1_03", "bad": "react_r1_05", "surprised": "react_r0_03"}

var character := "matthew"
var club_kind := "iron"
var frames := {}           # clip -> Array[Texture2D]
var card: MeshInstance3D
var mat: ShaderMaterial
var _template := {}
var _clip: Array = []
var _playing := false
var _t := 0.0
var _impact_sent := false
var _scale := 1.0
var _aspect := 0.5

func _init(char_id := "matthew") -> void:
	character = char_id

func _ready() -> void:
	_load()
	card = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(1, 1)
	q.center_offset = Vector3(0, 0.5, 0)
	card.mesh = q
	mat = ShaderMaterial.new()
	mat.shader = SHADER
	var rc: float = CHARACTERS[character].recolor
	mat.set_shader_parameter("recolor", rc >= 0.0)
	mat.set_shader_parameter("target_hue", maxf(rc, 0.0))
	card.material_override = mat
	card.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(card)
	_use("full")
	_show(_clip[0] if not _clip.is_empty() else null)

func display_name() -> String:
	return CHARACTERS[character].name

func _load() -> void:
	var f := FileAccess.open(CHAR_JSON, FileAccess.READ)
	var info: Dictionary = JSON.parse_string(f.get_as_text())
	for clip_name in CHARACTERS[character].clips:
		var src: Array = CHARACTERS[character].clips[clip_name]
		var arr: Array[Texture2D] = []
		for e in info[src[0]][src[1]]:
			arr.append(load("res://assets/characters/%s/%s" % [src[0], e.file]))
		frames[clip_name] = arr

static func reaction_texture(kind: String) -> Texture2D:
	var name: String = REACTIONS.get(kind, REACTIONS.good)
	return load("res://assets/characters/matthew/%s.png" % name)

func _use(template_name: String) -> void:
	_template = TEMPLATES[template_name].duplicate()
	var clip_name: String = _template.clip
	if template_name == "chip" and CHARACTERS[character].chip_clip != "":
		# this character has its own drawn chip: use its frames with the chip template's timing
		clip_name = CHARACTERS[character].chip_clip
		_template = {"clip": clip_name, "back": [0, 1, 2, 3], "down": [4, 5, 6, 7], "impact": 1, "fps": 10.0}
	_clip = frames.get(clip_name, [])
	# size the card from the first frame: the drawn figure's height maps to BODY_HEIGHT
	if not _clip.is_empty():
		var img: Image = (_clip[0] as Texture2D).get_image()
		var used := img.get_used_rect()
		_scale = BODY_HEIGHT * float(img.get_height()) / maxf(used.size.y, 1.0)
		_aspect = float(img.get_width()) / float(img.get_height())

func _show(tex: Texture2D) -> void:
	if tex == null:
		return
	mat.set_shader_parameter("frame_tex", tex)
	var asp := float(tex.get_width()) / float(tex.get_height())
	card.scale = Vector3(_scale * asp, _scale, 1.0)

# ---------------------------------------------------------------- API shared with TGGolfer
func set_club(kind: String) -> void:
	club_kind = kind

func address(kind: String) -> void:
	club_kind = kind
	_playing = false
	_use("putt" if kind == "putter" else ("chip" if kind == "chip" else "full"))
	var back: Array = _template.back
	_show(_clip[back[0]])

func backswing(power: float) -> void:
	var back: Array = _template.back
	var i := clampi(int(round(clampf(power, 0.0, 1.0) * (back.size() - 1))), 0, back.size() - 1)
	_show(_clip[back[i]])

func swing() -> void:
	_playing = true
	_t = 0.0
	_impact_sent = false

func watch() -> void:
	pass          # the drawn follow-through holds on its last frame

func celebrate() -> void:
	pass          # reactions are shown as drawn portraits in the HUD (TGHud.show_reaction)

func frustrated() -> void:
	pass

func walk() -> void:
	pass

func stand() -> void:
	pass

func _process(delta: float) -> void:
	if not _playing:
		return
	_t += delta
	var down: Array = _template.down
	var i := int(_t * float(_template.fps))
	if i >= int(_template.impact) and not _impact_sent:
		_impact_sent = true
		impact.emit()
	if i >= down.size():
		i = down.size() - 1
		if _t > (down.size() + 4) / float(_template.fps):
			_playing = false
			swing_finished.emit()
	_show(_clip[down[i]])

## The drawn golfer stands on the far side of the ball from the face-on camera, centred on it (as drawn).
func place_at(ball: Vector3, target_dir: Vector3, ground_h: float) -> void:
	var fwd := Vector3(target_dir.x, 0, target_dir.z).normalized()
	var right := fwd.cross(Vector3.UP).normalized()
	global_position = Vector3(ball.x, ground_h, ball.z) - right * 0.12
