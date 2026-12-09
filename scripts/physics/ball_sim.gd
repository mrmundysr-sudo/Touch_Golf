class_name TGBallSim
extends RefCounted
## Steps one golf ball over a course (terrain heights, surfaces, trees, cup) at a fixed 120 Hz.
## No physics engine: the course answers height / normal / surface queries analytically, which keeps the simulation
## cheap on phones, identical in headless tests and in the game, and easy to replay for multiplayer.
##
## Course interface (duck-typed): height(x, z) -> float, normal(x, z) -> Vector3, surface(x, z) -> int (Surface),
## trees_near(pos, r) -> Array of [Vector3 base, trunk_radius, canopy_center: Vector3, canopy_radius],
## cup_position() -> Vector3.

signal bounced(pos: Vector3, surface: int, speed: float)
signal entered_water(pos: Vector3)
signal hit_tree(pos: Vector3)
signal holed(pos: Vector3)
signal came_to_rest(pos: Vector3, surface: int)

const CUP_RADIUS := 0.054
const MAX_TIME := 30.0

var phys := TGBallPhysics.new()
var course
var pos := Vector3.ZERO
var vel := Vector3.ZERO
var omega := Vector3.ZERO
var state := TGBallPhysics.State.REST
var launch_vla := 12.0
var impact_spin_rpm := 0.0
var time := 0.0
var carry_point := Vector3.INF
var apex := 0.0
var start_pos := Vector3.ZERO
var result := ""           # "", "rest", "holed", "water"
var bounces := 0
var _rng := RandomNumberGenerator.new()
var _tree_cooldown := 0.0

func _init(c = null) -> void:
	course = c

func hit(from: Vector3, v: Vector3, w: Vector3, vla_deg: float, seed_val: int = 1) -> void:
	pos = from
	start_pos = from
	vel = v
	omega = w
	launch_vla = vla_deg
	impact_spin_rpm = 0.0       # upstream passes rolloutImpactSpin = 0: roll-out friction follows the current spin
	state = TGBallPhysics.State.FLIGHT
	time = 0.0
	carry_point = Vector3.INF
	apex = from.y
	result = ""
	bounces = 0
	_rng.seed = seed_val
	# a putt (or a bump that starts on the ground) begins rolling straight away
	if vla_deg < 3.0:
		state = TGBallPhysics.State.ROLLOUT
		vel.y = 0.0

func is_moving() -> bool:
	return state != TGBallPhysics.State.REST

func surface_props(s: int) -> Dictionary:
	return TGBallPhysics.SURFACES.get(s, TGBallPhysics.SURFACES[TGBallPhysics.Surface.ROUGH])

## Advance by dt seconds (sub-stepped at 120 Hz).
func advance(dt: float) -> void:
	var n_steps := int(ceil(dt / TGBallPhysics.DT - 0.001))
	for i in n_steps:
		if state == TGBallPhysics.State.REST:
			return
		_step(TGBallPhysics.DT)

## Run to completion (headless prediction / tests). Returns a summary dictionary.
func run_to_rest() -> Dictionary:
	while state != TGBallPhysics.State.REST and time < MAX_TIME:
		_step(TGBallPhysics.DT)
	if state != TGBallPhysics.State.REST:
		_rest()
	return summary()

func summary() -> Dictionary:
	var flat := Vector2(pos.x - start_pos.x, pos.z - start_pos.z).length()
	var carry := Vector2(carry_point.x - start_pos.x, carry_point.z - start_pos.z).length() if carry_point != Vector3.INF else flat
	return {"carry_m": carry, "total_m": flat, "apex_m": apex - start_pos.y, "time_s": time, "result": result,
		"surface": course.surface(pos.x, pos.z) if course else 0, "pos": pos}

func _rest() -> void:
	state = TGBallPhysics.State.REST
	vel = Vector3.ZERO
	omega = Vector3.ZERO
	if result == "":
		result = "rest"
	came_to_rest.emit(pos, course.surface(pos.x, pos.z) if course else 0)

func _ground_h(x: float, z: float) -> float:
	return course.height(x, z) if course else 0.0

func _step(dt: float) -> void:
	time += dt
	var gh := _ground_h(pos.x, pos.z)
	var surf_id: int = course.surface(pos.x, pos.z) if course else TGBallPhysics.Surface.FAIRWAY
	var surf := surface_props(surf_id)
	if state == TGBallPhysics.State.FLIGHT:
		var air_v := vel - phys.wind_at(pos.y - gh)
		var f := Vector3(0, -TGBallPhysics.G * TGBallPhysics.MASS, 0) + phys.air_forces(air_v, omega, launch_vla)
		vel += f / TGBallPhysics.MASS * dt
		omega += (-TGBallPhysics.INERTIA * omega / TGBallPhysics.SPIN_DECAY_TAU) / TGBallPhysics.INERTIA * dt
		pos += vel * dt
		apex = maxf(apex, pos.y)
		_trees(dt)
		gh = _ground_h(pos.x, pos.z)
		if pos.y - TGBallPhysics.RADIUS <= gh and vel.y < 0.0:
			_impact(gh)
	else:
		var n: Vector3 = course.normal(pos.x, pos.z) if course else Vector3.UP
		var f := phys.ground_forces(vel, omega, n, surf, impact_spin_rpm)
		var t := phys.ground_torque(vel, omega, n, surf, impact_spin_rpm)
		var v_before := vel
		vel += f / TGBallPhysics.MASS * dt
		# friction can only stop the ball, never reverse it within one step
		if v_before.length() > 0.0 and vel.dot(v_before) < 0.0 and (v_before - n * v_before.dot(n)).length() < 0.3:
			vel = Vector3.ZERO
		omega += t / TGBallPhysics.INERTIA * dt
		pos += vel * dt
		gh = _ground_h(pos.x, pos.z)
		if pos.y - TGBallPhysics.RADIUS > gh + 0.05 and vel.y > 0.5:
			state = TGBallPhysics.State.FLIGHT      # hopped off a ridge
		else:
			pos.y = gh + TGBallPhysics.RADIUS
		if _check_cup():
			return
		surf_id = course.surface(pos.x, pos.z) if course else surf_id
		if surf_id == TGBallPhysics.Surface.WATER:
			_water()
			return
		if vel.length() < 0.05 and omega.length() < 0.5:
			# on a slope the ball keeps rolling unless friction can hold it
			var slope_acc := (Vector3(0, -TGBallPhysics.G, 0) - n * n.dot(Vector3(0, -TGBallPhysics.G, 0))).length()
			if slope_acc < float(surface_props(surf_id).rolling) * TGBallPhysics.G * 1.6:
				_rest()

func _impact(gh: float) -> void:
	var surf_id: int = course.surface(pos.x, pos.z) if course else TGBallPhysics.Surface.FAIRWAY
	pos.y = gh + TGBallPhysics.RADIUS
	if carry_point == Vector3.INF:
		carry_point = pos
	if surf_id == TGBallPhysics.Surface.WATER:
		_water()
		return
	var n: Vector3 = course.normal(pos.x, pos.z) if course else Vector3.UP
	var speed := vel.length()
	var r := phys.bounce(vel, omega, n, TGBallPhysics.State.FLIGHT if bounces == 0 else TGBallPhysics.State.ROLLOUT, surface_props(surf_id))
	vel = r[0]
	omega = r[1]
	bounces += 1
	bounced.emit(pos, surf_id, speed)
	if vel.dot(n) > 0.6:
		state = TGBallPhysics.State.FLIGHT       # still bouncing
	else:
		vel -= n * vel.dot(n)
		state = TGBallPhysics.State.ROLLOUT
	if surf_id == TGBallPhysics.Surface.BUNKER and speed < 30.0:
		vel *= 0.35                              # sand swallows most of the energy
	_check_cup()

func _check_cup() -> bool:
	if not course:
		return false
	var cup: Vector3 = course.cup_position()
	var d := Vector2(pos.x - cup.x, pos.z - cup.z).length()
	var ground_speed := Vector2(vel.x, vel.z).length()
	# captured when it reaches the hole slowly enough (a firm putt lips over), or drops straight in from the air
	if d < CUP_RADIUS and (ground_speed < 1.6 or (state == TGBallPhysics.State.FLIGHT and vel.y < 0.0 and ground_speed < 4.0)):
		pos = Vector3(cup.x, cup.y - 0.06, cup.z)
		result = "holed"
		holed.emit(pos)
		state = TGBallPhysics.State.REST
		vel = Vector3.ZERO
		omega = Vector3.ZERO
		return true
	return false

func _water() -> void:
	result = "water"
	entered_water.emit(pos)
	state = TGBallPhysics.State.REST
	vel = Vector3.ZERO
	omega = Vector3.ZERO

func _trees(dt: float) -> void:
	if not course or not course.has_method("trees_near"):
		return
	_tree_cooldown -= dt
	if _tree_cooldown > 0.0:
		return
	for t in course.trees_near(pos, 8.0):
		var base: Vector3 = t[0]
		var trunk_r: float = t[1]
		var cc: Vector3 = t[2]
		var cr: float = t[3]
		# trunk: a vertical cylinder from the ground up to the canopy
		var dxz := Vector2(pos.x - base.x, pos.z - base.z)
		if pos.y < cc.y and dxz.length() < trunk_r + TGBallPhysics.RADIUS:
			var nrm := Vector3(dxz.x, 0, dxz.y).normalized()
			vel = vel - nrm * (1.6 * vel.dot(nrm))
			vel *= 0.45
			_tree_cooldown = 0.15
			hit_tree.emit(pos)
			return
		# canopy: leaves and branches slow the ball and knock it about
		if pos.distance_to(cc) < cr:
			var sp := vel.length()
			vel *= 0.55
			vel += Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-1.0, 0.3), _rng.randf_range(-1, 1)) * sp * 0.18
			omega *= 0.5
			_tree_cooldown = 0.12
			hit_tree.emit(pos)
			return
