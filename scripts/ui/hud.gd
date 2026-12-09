class_name TGHud
extends Control
## Heads-up display on paper cards: hole / par / strokes, distance and lie, wind, club selector, aim and camera
## buttons, spin pad, swing meter with the "power to reach the target" marker, banners and the scorecard.
## Built in code so the artists can later restyle it with a Theme without touching game logic.
## Only buttons stop touches; every container passes touches through to the swing.

signal club_step(dir: int)
signal aim_step(dir: int)
signal camera_cycle
signal spin_changed(spin: Vector2)
signal play_again
signal new_hole

const FONT := preload("res://assets/fonts/Outfit-Bold.ttf")
const PAPER := Color(0.97, 0.94, 0.86, 0.92)
const INK := Color(0.18, 0.16, 0.14)

var lbl_hole: Label
var lbl_strokes: Label
var lbl_dist: Label
var lbl_lie: Label
var lbl_wind: Label
var wind_arrow: Control
var lbl_club: Label
var lbl_club_sub: Label
var lbl_view: Label
var banner: Label
var hint: Label
var meter: Control
var spin_pad: Control
var scorecard: PanelContainer
var portrait: TextureRect
var portrait_name: Label
var lbl_score: Label
var power := 0.0
var target_power := -1.0
var wind_angle := 0.0
var spin := Vector2.ZERO
var _banner_t := 0.0
var _aim_hold := 0
var _aim_t := 0.0

func _ready() -> void:
	set_anchors_preset(PRESET_FULL_RECT)
	# under a CanvasLayer the HUD must be sized explicitly, or every anchored card lays out against a 0x0 parent
	_fit()
	get_viewport().size_changed.connect(_fit)
	mouse_filter = MOUSE_FILTER_IGNORE
	theme = Theme.new()
	theme.default_font = FONT
	theme.default_font_size = 22
	theme.set_color("font_color", "Label", INK)
	theme.set_color("font_color", "Button", INK)
	theme.set_color("font_hover_color", "Button", INK)
	theme.set_color("font_pressed_color", "Button", INK)
	for st in ["normal", "hover", "pressed", "focus"]:
		var sb := _paper_box(PAPER if st != "pressed" else PAPER.darkened(0.12), 14)
		theme.set_stylebox(st, "Button", sb)
	_build()

## Pin a control to an anchor point (ax, ay in 0..1 of the screen) with a pixel offset; survives resizes.
static func _place(c: Control, ax: float, ay: float, ox: float, oy: float) -> void:
	c.anchor_left = ax
	c.anchor_right = ax
	c.anchor_top = ay
	c.anchor_bottom = ay
	c.offset_left = ox
	c.offset_top = oy
	c.offset_right = ox + c.custom_minimum_size.x
	c.offset_bottom = oy + c.custom_minimum_size.y

func _fit() -> void:
	position = Vector2.ZERO
	size = get_viewport().get_visible_rect().size

static func _paper_box(col: Color, radius := 12) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = col
	sb.border_color = INK
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	return sb

func _card(anchor: int, pos: Vector2) -> VBoxContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _paper_box(PAPER))
	p.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(p)
	var a: Vector2 = {PRESET_TOP_LEFT: Vector2(0, 0), PRESET_CENTER_TOP: Vector2(0.5, 0), PRESET_TOP_RIGHT: Vector2(1, 0), PRESET_BOTTOM_LEFT: Vector2(0, 1)}.get(anchor, Vector2.ZERO)
	_place(p, a.x, a.y, pos.x, pos.y)
	var v := VBoxContainer.new()
	v.mouse_filter = MOUSE_FILTER_IGNORE
	v.add_theme_constant_override("separation", 0)
	p.add_child(v)
	return v

func _label(parent: Control, text: String, size := 22, align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.horizontal_alignment = align
	l.mouse_filter = MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l

func _button(text: String, size := 26) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", size)
	b.focus_mode = FOCUS_NONE
	b.custom_minimum_size = Vector2(64, 60)
	add_child(b)
	return b

func _build() -> void:
	var hole_card := _card(PRESET_TOP_LEFT, Vector2(16, 16))
	lbl_hole = _label(hole_card, "Hole 1  •  Par 4", 24)
	lbl_strokes = _label(hole_card, "Stroke 1", 20)
	var dist_card := _card(PRESET_CENTER_TOP, Vector2(-110, 16))
	lbl_dist = _label(dist_card, "— yds", 30, HORIZONTAL_ALIGNMENT_CENTER)
	lbl_lie = _label(dist_card, "Tee", 18, HORIZONTAL_ALIGNMENT_CENTER)
	dist_card.get_parent().custom_minimum_size = Vector2(220, 0)
	var wind_card := _card(PRESET_TOP_RIGHT, Vector2(-150, 16))
	wind_card.get_parent().custom_minimum_size = Vector2(134, 0)
	wind_arrow = Control.new()
	wind_arrow.custom_minimum_size = Vector2(110, 54)
	wind_arrow.mouse_filter = MOUSE_FILTER_IGNORE
	wind_arrow.draw.connect(_draw_wind)
	wind_card.add_child(wind_arrow)
	lbl_wind = _label(wind_card, "Calm", 18, HORIZONTAL_ALIGNMENT_CENTER)
	# club selector (bottom left)
	var prev := _button("◀")
	_place(prev, 0, 1, 16, -82)
	prev.pressed.connect(func(): club_step.emit(-1))   # longer club
	var club_card := _card(PRESET_BOTTOM_LEFT, Vector2(88, -94))
	club_card.get_parent().custom_minimum_size = Vector2(170, 0)
	lbl_club = _label(club_card, "Driver", 26, HORIZONTAL_ALIGNMENT_CENTER)
	lbl_club_sub = _label(club_card, "248 yds", 16, HORIZONTAL_ALIGNMENT_CENTER)
	var nxt := _button("▶")
	_place(nxt, 0, 1, 266, -82)
	nxt.pressed.connect(func(): club_step.emit(1))    # shorter club
	# aim (bottom centre-left) and camera (bottom right)
	for d in [-1, 1]:
		var b := _button("⟲" if d < 0 else "⟳", 30)
		_place(b, 0, 1, 350 + (0 if d < 0 else 76), -82)
		b.button_down.connect(func(): _aim_hold = d; _aim_t = 0.0; aim_step.emit(d))
		b.button_up.connect(func(): _aim_hold = 0)
	var cam := _button("View", 22)
	cam.custom_minimum_size = Vector2(104, 60)
	_place(cam, 1, 1, -120, -82)
	cam.pressed.connect(func(): camera_cycle.emit())
	lbl_view = _label(self, "Behind", 16, HORIZONTAL_ALIGNMENT_CENTER)
	lbl_view.custom_minimum_size = Vector2(104, 20)
	_place(lbl_view, 1, 1, -120, -108)
	# spin pad: tap where on the ball to strike (top = topspin, bottom = backspin, sides = curve)
	spin_pad = Control.new()
	spin_pad.custom_minimum_size = Vector2(74, 74)
	spin_pad.size = Vector2(74, 74)
	_place(spin_pad, 1, 1, -212, -90)
	spin_pad.mouse_filter = MOUSE_FILTER_STOP
	spin_pad.draw.connect(_draw_spin)
	spin_pad.gui_input.connect(_spin_input)
	add_child(spin_pad)
	# swing meter (right edge)
	meter = Control.new()
	meter.custom_minimum_size = Vector2(44, 300)
	_place(meter, 1, 0.5, -70, -170)
	meter.mouse_filter = MOUSE_FILTER_IGNORE
	meter.draw.connect(_draw_meter)
	add_child(meter)
	hint = _label(self, "Pull down, then flick up to swing", 20, HORIZONTAL_ALIGNMENT_CENTER)
	hint.custom_minimum_size = Vector2(500, 30)
	_place(hint, 0.5, 1, -250, -140)
	hint.add_theme_color_override("font_color", Color(0.98, 0.96, 0.9))
	hint.add_theme_color_override("font_outline_color", INK)
	hint.add_theme_constant_override("outline_size", 6)
	banner = _label(self, "", 54, HORIZONTAL_ALIGNMENT_CENTER)
	banner.custom_minimum_size = Vector2(800, 80)
	_place(banner, 0.5, 0.5, -400, -140)
	banner.add_theme_color_override("font_color", Color(0.98, 0.95, 0.86))
	banner.add_theme_color_override("font_outline_color", INK)
	banner.add_theme_constant_override("outline_size", 12)
	_build_scorecard()
	# golfer portrait (drawn reactions), top-left under the hole card
	var pc := _card(PRESET_TOP_LEFT, Vector2(16, 100))
	portrait = TextureRect.new()
	portrait.custom_minimum_size = Vector2(120, 120)
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.mouse_filter = MOUSE_FILTER_IGNORE
	pc.add_child(portrait)
	portrait_name = _label(pc, "", 16, HORIZONTAL_ALIGNMENT_CENTER)
	pc.get_parent().visible = false

func _build_scorecard() -> void:
	scorecard = PanelContainer.new()
	scorecard.add_theme_stylebox_override("panel", _paper_box(Color(0.98, 0.95, 0.87, 0.97), 18))
	scorecard.custom_minimum_size = Vector2(420, 280)
	_place(scorecard, 0.5, 0.5, -210, -150)
	scorecard.visible = false
	add_child(scorecard)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	scorecard.add_child(v)
	_label(v, "Scorecard", 34, HORIZONTAL_ALIGNMENT_CENTER)
	lbl_score = _label(v, "", 24, HORIZONTAL_ALIGNMENT_CENTER)
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 16)
	v.add_child(h)
	for pair in [["Play again", play_again], ["New hole", new_hole]]:
		var b := Button.new()
		b.text = pair[0]
		b.focus_mode = FOCUS_NONE
		b.custom_minimum_size = Vector2(170, 62)
		var sig: Signal = pair[1]
		b.pressed.connect(func(): sig.emit())
		h.add_child(b)

# ---------------------------------------------------------------- updates from the game
func set_hole(num: int, par: int, length_yd: int) -> void:
	lbl_hole.text = "Hole %d  •  Par %d  •  %d yds" % [num, par, length_yd]

func set_strokes(n: int) -> void:
	lbl_strokes.text = "Stroke %d" % (n + 1)

func set_distance(yd: float, lie: String, putting: bool) -> void:
	lbl_dist.text = ("%.0f ft" % (yd * 3.0)) if putting else ("%.0f yds" % yd)
	lbl_lie.text = lie

func set_wind(speed_mph: float, screen_angle: float) -> void:
	wind_angle = screen_angle
	lbl_wind.text = "Calm" if speed_mph < 1.0 else "%.0f mph" % speed_mph
	wind_arrow.queue_redraw()

func set_club(name: String, carry_yd: float) -> void:
	lbl_club.text = name
	lbl_club_sub.text = ("up to %.0f ft" % (carry_yd * 3.0)) if name == "Putter" else ("%.0f yds" % carry_yd)

func set_view(name: String) -> void:
	lbl_view.text = name

func set_power(p: float, target: float) -> void:
	power = p
	target_power = target
	meter.queue_redraw()

func show_banner(text: String, secs := 2.2) -> void:
	banner.text = text
	_banner_t = secs
	banner.modulate.a = 1.0

func show_reaction(tex: Texture2D, who: String) -> void:
	portrait.texture = tex
	portrait_name.text = who
	portrait.get_parent().get_parent().visible = tex != null

func show_hint(text: String) -> void:
	hint.text = text
	hint.visible = text != ""

func show_scorecard(text: String) -> void:
	lbl_score.text = text
	scorecard.visible = true

func hide_scorecard() -> void:
	scorecard.visible = false

func _process(delta: float) -> void:
	if _banner_t > 0.0:
		_banner_t -= delta
		banner.modulate.a = clampf(_banner_t / 0.4, 0.0, 1.0)
	if _aim_hold != 0:
		_aim_t += delta
		if _aim_t > 0.25:
			aim_step.emit(_aim_hold)

# ---------------------------------------------------------------- drawing
func _draw_meter() -> void:
	var r := Rect2(Vector2(6, 0), Vector2(32, 300))
	meter.draw_style_box(_paper_box(PAPER, 10), r)
	var full := 300.0 / 1.12
	var fill := clampf(power, 0.0, 1.12) * full
	var col := Color(0.35, 0.58, 0.30) if power <= 1.0 else Color(0.85, 0.35, 0.25)
	meter.draw_rect(Rect2(Vector2(10, 300 - fill), Vector2(24, maxf(fill - 4, 0))), col)
	meter.draw_line(Vector2(0, 300 - full), Vector2(44, 300 - full), INK, 3.0)
	if target_power >= 0.0:
		var y := 300 - clampf(target_power, 0.0, 1.12) * full
		meter.draw_line(Vector2(-6, y), Vector2(50, y), Color(0.8, 0.25, 0.2), 4.0)
		meter.draw_string(FONT, Vector2(-44, y + 6), "pin", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(0.8, 0.25, 0.2))

func _draw_wind() -> void:
	var c := Vector2(55, 27)
	var d := Vector2.from_angle(wind_angle) * 22.0
	wind_arrow.draw_line(c - d, c + d, INK, 4.0, true)
	wind_arrow.draw_line(c + d, c + d - d.rotated(0.5) * 0.45, INK, 4.0, true)
	wind_arrow.draw_line(c + d, c + d - d.rotated(-0.5) * 0.45, INK, 4.0, true)

func _draw_spin() -> void:
	var c := spin_pad.size * 0.5
	spin_pad.draw_circle(c, 34, PAPER)
	spin_pad.draw_arc(c, 34, 0, TAU, 40, INK, 2.5, true)
	spin_pad.draw_line(c - Vector2(0, 26), c + Vector2(0, 26), Color(INK, 0.3), 1.5)
	spin_pad.draw_line(c - Vector2(26, 0), c + Vector2(26, 0), Color(INK, 0.3), 1.5)
	spin_pad.draw_circle(c + Vector2(spin.x, -spin.y) * 22.0, 7, Color(0.8, 0.25, 0.2))

func _spin_input(ev: InputEvent) -> void:
	var pos := Vector2.ZERO
	# Controls receive mouse events (real, or emulated from touch): one path only
	if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
		pos = ev.position
	elif ev is InputEventMouseMotion and (ev.button_mask & MOUSE_BUTTON_MASK_LEFT):
		pos = ev.position
	else:
		return
	var v := (pos - spin_pad.size * 0.5) / 26.0
	if v.length() > 1.0:
		v = v.normalized()
	spin = Vector2(v.x, -v.y)
	if spin.length() < 0.18:
		spin = Vector2.ZERO
	spin_changed.emit(spin)
	spin_pad.queue_redraw()
	spin_pad.accept_event()
