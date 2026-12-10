class_name TGGolfGame
extends Node3D
## One playable hole: tee to green, clubs, touch swing, ball physics, camera, putting, penalties and scoring.
##
## Flow: AIM -> (wind-up / swing) -> SWING (character) -> impact -> FLIGHT (physics) -> rest -> AIM ... -> HOLED.
## The character and the ball are decoupled: the golfer's `impact` signal (or a fallback timer) launches the ball.
##
## Dev switches (environment): TG_SEED=<int> hole seed, TG_VIEW=0..2 camera, TG_NO_POST=1 disables the paper pass,
## TG_NO_SHADOWS=1, TG_LOW=1 (Low quality tier: no tree outlines / paper pass / shadows, 75 % 3D resolution),
## TG_SCALE=0.5..1 (3D render scale).

signal shot_started(club: int, power: float, accuracy: float)
signal ball_stopped(result: String, surface: int)
signal hole_finished(strokes: int, par: int)

enum Phase { LOADING, AIM, SWING, FLIGHT, BETWEEN, HOLED }

const S := TGBallPhysics.Surface
const SURFACE_NAMES := {0: "Fairway", 1: "Rough", 2: "Green", 3: "Fringe", 4: "Tee", 5: "Bunker", 6: "Water", 7: "Deep rough"}
const MAX_STROKES := 10
const BALL_VISUAL_RADIUS := TGBallPhysics.RADIUS

var phase := Phase.LOADING
var data: TGHoleData
var course: TGCourse
var view: TGCourseView
var golfer          # TGDrawnGolfer (studio drawings) or TGGolfer (placeholder 3D rig): same API
var cam: TGCameraRig
var hud: TGHud
var clubs := TGClubs.new()
var sim: TGBallSim
var swing := TGSwingInput.new()
var rng := RandomNumberGenerator.new()

var ball_node: MeshInstance3D
var marker: MeshInstance3D
var tracer: MeshInstance3D
var _tracer_pts := PackedVector3Array()
var ball_pos := Vector3.ZERO
var last_pos := Vector3.ZERO
var aim_yaw := 0.0
var club := 0
var spin := Vector2.ZERO
var strokes := 0
var shot_log: Array = []
var _pending_shot := {}
var _impact_timer := -1.0
var _between_t := 0.0
var _after_rest := ""
var seed_val := 4242
var low_quality := false
var drawn := true
var _in_swing_view := false
var _follow_delay := 0.0
var load_ms := {}

func _ready() -> void:
	var s := OS.get_environment("TG_SEED")
	seed_val = int(s) if s != "" else seed_val
	rng.seed = seed_val * 31 + 7
	var t := Time.get_ticks_usec()
	low_quality = OS.get_environment("TG_LOW") == "1"
	TGEnvironment.create(self, OS.get_environment("TG_NO_POST") != "1" and not low_quality, OS.get_environment("TG_NO_SHADOWS") != "1" and not low_quality)
	var sc := float(OS.get_environment("TG_SCALE")) if OS.get_environment("TG_SCALE") != "" else (0.75 if low_quality else 1.0)
	get_viewport().scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	get_viewport().scaling_3d_scale = sc
	cam = TGCameraRig.new()
	cam.view = int(OS.get_environment("TG_VIEW")) if OS.get_environment("TG_VIEW") != "" else 0
	add_child(cam)
	cam.current = true
	var layer := CanvasLayer.new()
	layer.layer = 5
	add_child(layer)
	hud = TGHud.new()
	layer.add_child(hud)
	hud.club_step.connect(func(d): _set_club(clampi(club + d, 0, TGClubs.PUTTER), true))
	hud.aim_step.connect(func(d): _aim_by(d * 0.6))
	hud.camera_cycle.connect(_cycle_view)
	hud.spin_changed.connect(func(v): spin = v)
	hud.play_again.connect(func(): start_hole(seed_val))
	hud.new_hole.connect(func(): start_hole(randi() % 100000))
	swing.wound.connect(_on_wound)
	swing.swung.connect(_on_swung)
	swing.cancelled.connect(_on_cancel)
	_make_ball()
	# golfers: skeletal 2D rig (default; TG_GOLFER=matthew2d / riley2d), drawn-frame fallback (TG_GOLFER=drawn /
	# blue), placeholder 3D rig (TG_GOLFER=rig). A character.json path (res://...) loads any character package
	# (e.g. the v2 TEST fixture on desktop). All share one API.
	var gkind := OS.get_environment("TG_GOLFER")
	if gkind == "rig":
		golfer = TGGolfer.new()
	elif gkind in ["drawn", "matthew", "blue"]:
		golfer = TGDrawnGolfer.new("blue" if gkind == "blue" else "matthew")
	else:
		# res://.../character.json, rig:<id> (any package in assets/characters2d), riley2d, default matthew
		var cid := "matthew"
		if gkind.begins_with("res://"):
			cid = gkind
		elif gkind.begins_with("rig:"):
			cid = gkind.substr(4)
		elif gkind == "riley2d":
			cid = "riley"
		golfer = TGRigGolfer.new(cid)
	drawn = not (golfer is TGGolfer)       # drawn styles: face-on swing view, portrait reactions
	add_child(golfer)
	golfer.impact.connect(_on_impact)
	load_ms["setup"] = (Time.get_ticks_usec() - t) / 1000.0
	start_hole(seed_val)

# ------------------------------------------------------------------ hole setup
func start_hole(new_seed: int) -> void:
	seed_val = new_seed
	var t := Time.get_ticks_usec()
	if view:
		view.queue_free()
	# always build from the decoded bytes, exactly as a downloaded / shared hole would be
	data = TGHoleData.decode(TGHoleGenerator.generate(seed_val).encode())
	load_ms["generate"] = (Time.get_ticks_usec() - t) / 1000.0
	t = Time.get_ticks_usec()
	course = TGCourse.new(data)
	load_ms["course"] = (Time.get_ticks_usec() - t) / 1000.0
	t = Time.get_ticks_usec()
	view = TGCourseView.new()
	view.tree_outlines = not low_quality
	add_child(view)
	view.build(course)
	load_ms["view"] = (Time.get_ticks_usec() - t) / 1000.0
	cam.course = course
	sim = TGBallSim.new(course)
	var wdir := deg_to_rad(data.wind_dir_deg)
	sim.phys.wind = Vector3(sin(wdir), 0, -cos(wdir)) * data.wind_speed
	strokes = 0
	shot_log.clear()
	hud.hide_scorecard()
	ball_pos = Vector3(data.tee.x, course.height(data.tee.x, data.tee.y) + 0.04 + BALL_VISUAL_RADIUS, data.tee.y)   # on a tee peg
	last_pos = ball_pos
	var length_yd := _path_length() * TGBallPhysics.YARDS_PER_METER
	hud.set_hole(1, data.par, int(length_yd))
	hud.show_banner("Par %d  •  %d yds" % [data.par, int(length_yd)], 2.6)
	_prepare_shot(true)
	print("[TouchGolf] hole seed %d loaded: %s  view %s" % [seed_val, load_ms, view.stats])

func _path_length() -> float:
	var l := 0.0
	for i in range(1, data.spine.size()):
		l += data.spine[i].distance_to(data.spine[i - 1])
	return l

func _make_ball() -> void:
	ball_node = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = BALL_VISUAL_RADIUS
	sm.height = BALL_VISUAL_RADIUS * 2
	sm.radial_segments = 12
	sm.rings = 6
	ball_node.mesh = sm
	ball_node.material_override = TGCourseView.toon(Color(0.98, 0.98, 0.96), true, 0.006)
	add_child(ball_node)
	marker = MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 2.2
	tm.outer_radius = 2.7
	tm.rings = 24
	tm.ring_segments = 6
	marker.mesh = tm
	marker.material_override = TGCourseView.toon(Color(0.85, 0.3, 0.22), false)
	marker.scale = Vector3(1, 0.05, 1)
	add_child(marker)
	tracer = MeshInstance3D.new()
	tracer.mesh = ImmediateMesh.new()
	var tmat := StandardMaterial3D.new()
	tmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	tmat.albedo_color = Color(0.25, 0.22, 0.2)
	tracer.material_override = tmat
	tracer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(tracer)

# ------------------------------------------------------------------ aiming
func _aim_dir() -> Vector3:
	return Vector3(sin(aim_yaw), 0, -cos(aim_yaw))

func _lie() -> int:
	return course.surface(ball_pos.x, ball_pos.z)

func _on_tee() -> bool:
	return strokes == 0

func _prepare_shot(snap: bool) -> void:
	phase = Phase.AIM
	var pin := course.cup
	var dist := Vector2(pin.x - ball_pos.x, pin.z - ball_pos.z).length()
	var lie := _lie()
	_set_club(clubs.auto_club(dist, lie, _on_tee()), false)
	# smart aim: at the pin when reachable, otherwise at the fairway along the playing line
	var target := pin
	var carry := clubs.full_carry(club)
	if dist > carry * 1.02 and not TGClubs.is_putter(club):
		target = _spine_point_at(ball_pos, carry)
	aim_yaw = atan2(target.x - ball_pos.x, -(target.z - ball_pos.z))
	ball_node.position = ball_pos
	_refresh_aim(snap)
	hud.set_strokes(strokes)
	hud.set_distance(dist * TGBallPhysics.YARDS_PER_METER, SURFACE_NAMES.get(lie, "?"), TGClubs.is_putter(club))
	var wind_rel := sim.phys.wind.rotated(Vector3.UP, aim_yaw)   # screen-relative: up = along the aim
	hud.set_wind(sim.phys.wind.length() / TGBallPhysics.MPS_PER_MPH, atan2(wind_rel.z, wind_rel.x))
	hud.show_hint("Pull down, then flick up to swing" if strokes < 2 else "")
	golfer.visible = not drawn

func _spine_point_at(from: Vector3, reach: float) -> Vector3:
	var best := Vector3.ZERO
	var best_err := 1e9
	for i in data.spine.size():
		var p := data.spine[i]
		var d := Vector2(p.x - from.x, p.y - from.z).length()
		if d > reach * 1.02:
			continue
		var err := reach - d
		if err < best_err and Vector2(p.x - course.cup.x, p.y - course.cup.z).length() < Vector2(from.x - course.cup.x, from.z - course.cup.z).length():
			best_err = err
			best = Vector3(p.x, course.height(p.x, p.y), p.y)
	return best if best_err < 1e8 else course.cup

func _golfer_kind() -> String:
	var kind: String = TGClubs.SET[club][4]
	if kind == "putter":
		return "putter"
	if drawn and kind == "wedge" and _target_distance() < 45.0:
		return "chip"
	return kind if kind != "wedge" else "iron"

func _react(kind: String) -> void:
	if golfer is TGRigGolfer:
		(golfer as TGRigGolfer).react(kind)      # expression heads (characters with touch-character2d/2 expressions)
	if drawn:
		# reactions are still the drawn Matthew portraits (only he has reaction art); shown for the drawn golfer only
		hud.show_reaction(TGDrawnGolfer.reaction_texture(kind) if golfer is TGDrawnGolfer else null, golfer.display_name())

func _set_club(c: int, user: bool) -> void:
	club = c
	hud.set_club(TGClubs.club_name(club), clubs.full_carry(club) * TGBallPhysics.YARDS_PER_METER)
	golfer.set_club(_golfer_kind())
	if user and phase == Phase.AIM:
		_refresh_aim(false)

func _aim_by(deg: float) -> void:
	if phase != Phase.AIM:
		return
	aim_yaw += deg_to_rad(deg)
	_refresh_aim(false)

func _cycle_view() -> void:
	cam.view = (cam.view + 1) % 3
	hud.set_view(TGCameraRig.VIEW_NAMES[cam.view])
	if phase == Phase.AIM:
		_refresh_aim(false)

func _target_distance() -> float:
	var pin := course.cup
	return Vector2(pin.x - ball_pos.x, pin.z - ball_pos.z).length()

func _refresh_aim(snap: bool) -> void:
	var fwd := _aim_dir()
	var putting := TGClubs.is_putter(club)
	var reach := clubs.full_carry(club)
	var dist := _target_distance()
	var mark_d := minf(reach, dist) if putting else reach
	var mp := ball_pos + fwd * mark_d
	mp.y = course.height(mp.x, mp.z) + 0.05
	marker.position = mp
	marker.scale = Vector3(0.18, 0.05, 0.18) if putting else Vector3(1, 0.05, 1)
	marker.visible = true
	golfer.place_at(ball_pos, fwd, course.height(ball_pos.x, ball_pos.z))
	golfer.address(_golfer_kind())
	if drawn:
		golfer.visible = false          # aiming view reads the hole; the drawn golfer appears in the swing view
		_in_swing_view = false
		ball_node.visible = true
		_react("thinking")
	hud.set_power(0.0, clubs.power_for(club, dist) if dist < reach * 1.1 else -1.0)
	cam.address(ball_pos, fwd, course.cup if putting else mp, putting, snap)

# ------------------------------------------------------------------ input
func _unhandled_input(ev: InputEvent) -> void:
	if phase != Phase.AIM:
		return
	# keyboard (desktop testing / accessibility): arrows aim, Q/E club, C view, Space = one-button swing
	if ev is InputEventKey and not ev.echo:
		var k := ev as InputEventKey
		match k.keycode:
			KEY_LEFT:
				if k.pressed: _aim_by(-1.0)
			KEY_RIGHT:
				if k.pressed: _aim_by(1.0)
			KEY_Q:
				if k.pressed: _set_club(clampi(club - 1, 0, TGClubs.PUTTER), true)
			KEY_E:
				if k.pressed: _set_club(clampi(club + 1, 0, TGClubs.PUTTER), true)
			KEY_C:
				if k.pressed: _cycle_view()
			KEY_SPACE:
				swing.hold(k.pressed)
		return
	# touch swing: one input path only (desktop mice arrive here as emulated touches)
	if ev is InputEventScreenTouch or ev is InputEventScreenDrag:
		swing.view_size = get_viewport().get_visible_rect().size
		if swing.handle(ev):
			get_viewport().set_input_as_handled()

func _enter_swing_view() -> void:
	if not drawn or _in_swing_view:
		return
	_in_swing_view = true
	golfer.visible = true
	ball_node.visible = not TGClubs.is_putter(club) and false   # the drawing carries its own ball until impact
	cam.swing_view(ball_pos, _aim_dir(), TGClubs.is_putter(club))

func _on_wound(p: float) -> void:
	_enter_swing_view()
	golfer.backswing(p)
	var dist := _target_distance()
	hud.set_power(p, clubs.power_for(club, dist) if dist < clubs.full_carry(club) * 1.1 else -1.0)
	hud.show_hint("")

func _on_cancel() -> void:
	if phase == Phase.AIM:
		golfer.address(golfer.club_kind)
		hud.set_power(0.0, hud.target_power)
		if drawn:
			_refresh_aim(false)

func _on_swung(p: float, acc: float) -> void:
	if phase != Phase.AIM:
		return
	_pending_shot = {"power": p, "accuracy": acc}
	_enter_swing_view()
	phase = Phase.SWING
	marker.visible = false
	golfer.swing()
	_impact_timer = 0.6           # fallback in case the character has no impact event
	shot_started.emit(club, p, acc)

## Programmatic swing (tests / replays / remote players): same path as a finger.
func take_shot(p: float, acc: float) -> void:
	_on_swung(p, acc)

func _on_impact() -> void:
	if phase != Phase.SWING:
		return
	_impact_timer = -1.0
	var lie := _lie()
	var s := TGClubs.shot(club, _pending_shot.power, _pending_shot.accuracy, spin if not TGClubs.is_putter(club) else Vector2.ZERO, lie, rng)
	var l := TGBallPhysics.launch(s.speed_mph, s.vla, s.hla, s.spin, s.axis, _aim_dir())
	sim.phys.configure_for_launch(s.speed_mph, s.vla, s.spin)
	last_pos = ball_pos
	sim.hit(ball_pos, l[0], l[1], s.vla, seed_val * 100 + strokes)
	strokes += 1
	shot_log.append({"club": TGClubs.club_name(club), "power": snappedf(_pending_shot.power, 0.01), "accuracy": snappedf(_pending_shot.accuracy, 0.01),
		"lie": SURFACE_NAMES.get(lie, "?"), "speed_mph": snappedf(s.speed_mph, 0.1)})
	_tracer_pts = PackedVector3Array([ball_pos])
	phase = Phase.FLIGHT
	golfer.watch()
	ball_node.visible = true
	_follow_delay = 0.55 if drawn else 0.0     # hold the face-on view for the follow-through
	hud.set_strokes(strokes - 1)
	hud.set_power(0.0, -1.0)

# ------------------------------------------------------------------ frame loop
func _process(delta: float) -> void:
	swing.tick(delta)
	if view:
		view.set_wind(sim.phys.wind if sim else Vector3.ZERO)
	if phase == Phase.SWING and _impact_timer > 0.0:
		_impact_timer -= delta
		if _impact_timer <= 0.0:
			_on_impact()
	elif phase == Phase.FLIGHT:
		_tracer_pts.append(sim.pos)
		_draw_tracer()
		_follow_delay -= delta
		if _follow_delay <= 0.0:
			if drawn and _in_swing_view:
				_in_swing_view = false
				golfer.visible = false
			cam.follow(sim.pos, sim.vel, last_pos)
	elif phase == Phase.BETWEEN:
		_between_t -= delta
		if _between_t <= 0.0:
			_next_after_rest()
	# keep the ball readable at a distance (visual only)
	var d := cam.global_position.distance_to(ball_node.global_position)
	ball_node.scale = Vector3.ONE * clampf(d * 0.035, 1.0, 9.0)

func _physics_process(delta: float) -> void:
	if phase != Phase.FLIGHT:
		return
	sim.advance(delta)
	ball_node.position = sim.pos
	if sim.state == TGBallPhysics.State.REST:
		_on_ball_rest()

func _draw_tracer() -> void:
	var im := tracer.mesh as ImmediateMesh
	im.clear_surfaces()
	if _tracer_pts.size() < 2:
		return
	im.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
	for p in _tracer_pts:
		im.surface_add_vertex(p)
	im.surface_end()

func _on_ball_rest() -> void:
	var res := sim.result
	var surf := course.surface(sim.pos.x, sim.pos.z)
	ball_stopped.emit(res, surf)
	shot_log[shot_log.size() - 1]["result"] = res
	shot_log[shot_log.size() - 1]["carry_yd"] = snappedf(sim.summary().carry_m * TGBallPhysics.YARDS_PER_METER, 0.1)
	shot_log[shot_log.size() - 1]["end_surface"] = SURFACE_NAMES.get(surf, "?")
	phase = Phase.BETWEEN
	_between_t = 1.4
	var pin_d := course.distance_to_pin(sim.pos)
	if res == "holed":
		_react("holed")
	elif res == "water" or not course.in_bounds(sim.pos.x, sim.pos.z):
		_react("bad")
	elif surf == S.GREEN and pin_d < 4.0:
		_react("great")
	elif surf == S.GREEN or surf == S.FAIRWAY or surf == S.FRINGE:
		_react("good")
	elif surf == S.BUNKER:
		_react("surprised")
	else:
		_react("meh")
	if res == "holed":
		_after_rest = "holed"
		_between_t = 0.6
	elif res == "water" or not course.in_bounds(sim.pos.x, sim.pos.z):
		strokes += 1
		_after_rest = "penalty"
		hud.show_banner("Water hazard  +1" if res == "water" else "Out of bounds  +1", 2.0)
		golfer.frustrated()
	else:
		_after_rest = "next"
		ball_pos = sim.pos
		# casual rule: a ball that stops within 30 cm of the cup is tapped in (one more stroke)
		if surf == S.GREEN and course.distance_to_pin(sim.pos) < 0.30:
			strokes += 1
			_after_rest = "holed"
			hud.show_banner("Tap-in", 1.2)
		elif strokes >= MAX_STROKES:
			_after_rest = "pickup"

func _next_after_rest() -> void:
	match _after_rest:
		"holed":
			_hole_out()
		"pickup":
			hud.show_banner("Picked up", 2.0)
			_finish(strokes + 1)
		"penalty":
			ball_pos = _drop_position(sim.pos, last_pos) if sim.result == "water" else last_pos
			_tracer_pts.clear()
			_draw_tracer()
			_prepare_shot(true)
		_:
			_tracer_pts.clear()
			_draw_tracer()
			_prepare_shot(true)

## Lateral-hazard style drop: back along the line of flight until clear of the water, two metres more.
func _drop_position(in_water: Vector3, from: Vector3) -> Vector3:
	var dir := Vector3(from.x - in_water.x, 0, from.z - in_water.z).normalized()
	var p := in_water
	for i in 200:
		p += dir * 1.0
		if course.surface(p.x, p.z) != S.WATER:
			p += dir * 2.0
			break
	p.y = course.height(p.x, p.z) + BALL_VISUAL_RADIUS
	return p

func _hole_out() -> void:
	phase = Phase.HOLED
	var diff := strokes - data.par
	var names := {-3: "Albatross!", -2: "Eagle!", -1: "Birdie!", 0: "Par", 1: "Bogey", 2: "Double bogey", 3: "Triple bogey"}
	var name: String = "Hole in one!" if strokes == 1 else names.get(diff, "+%d" % diff)
	hud.show_banner(name, 3.0)
	golfer.place_at(course.cup + Vector3(-1.2, 0, 1.0), Vector3(0, 0, -1), course.cup.y)
	if diff <= 0:
		golfer.celebrate()
	else:
		golfer.frustrated()
	_finish(strokes)

func _finish(total: int) -> void:
	phase = Phase.HOLED
	hole_finished.emit(total, data.par)
	var diff := total - data.par
	var text := "Strokes: %d   Par: %d\n%s" % [total, data.par, "Even" if diff == 0 else ("%+d" % diff)]
	get_tree().create_timer(2.2).timeout.connect(func(): hud.show_scorecard(text))
	print("[TouchGolf] HOLE FINISHED strokes=%d par=%d shots=%s" % [total, data.par, JSON.stringify(shot_log)])
