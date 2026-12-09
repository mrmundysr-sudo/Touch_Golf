class_name TGClubs
extends RefCounted
## Club set and shot shaping: turns (club, power, accuracy, spin control, lie) into launch numbers for the physics.
## Arcade-friendly: power is linear-ish in distance, the swing meter shows where 100 % lands, and the power needed
## to reach the target is computed from real simulated carries (no hand-tuned distance tables).

const S := TGBallPhysics.Surface

# name, full-swing ball speed (mph), launch angle (deg), backspin (rpm), kind
const SET := [
	["Driver", 150.0, 12.5, 2700.0, "wood"],
	["3 Wood", 140.0, 11.5, 3400.0, "wood"],
	["5 Wood", 132.0, 13.0, 4200.0, "wood"],
	["4 Hybrid", 125.0, 14.0, 4600.0, "iron"],
	["5 Iron", 118.0, 14.5, 5200.0, "iron"],
	["6 Iron", 113.0, 16.0, 5800.0, "iron"],
	["7 Iron", 107.0, 17.5, 6600.0, "iron"],
	["8 Iron", 101.0, 19.5, 7400.0, "iron"],
	["9 Iron", 95.0, 22.0, 8200.0, "iron"],
	["P Wedge", 88.0, 25.0, 8800.0, "wedge"],
	["S Wedge", 74.0, 30.0, 9600.0, "wedge"],
	["Putter", 0.0, 0.0, 0.0, "putter"],
]
const PUTTER := 11
const SAND_WEDGE := 10
const PUTT_MAX_MPS := 6.0

var _carry_tables := {}       # club -> PackedFloat32Array of carries (m) at POWERS
const POWERS := [0.15, 0.3, 0.45, 0.6, 0.75, 0.9, 1.0]
const PUTT_POWERS := [0.0, 0.03, 0.06, 0.1, 0.15, 0.22, 0.32, 0.45, 0.6, 0.8, 1.0]

static func club_name(i: int) -> String:
	return SET[i][0]

static func is_putter(i: int) -> bool:
	return i == PUTTER

## Launch numbers for a swing. accuracy: -1 (pulled / hooked left) .. +1 (pushed / sliced right); 0 is perfect.
## spin: x = side bias (-1 draw .. +1 fade), y = -1 topspin .. +1 extra backspin.
static func shot(club: int, power: float, accuracy: float, spin: Vector2, lie: int, rng: RandomNumberGenerator = null) -> Dictionary:
	if is_putter(club):
		var v := 0.12 + PUTT_MAX_MPS * clampf(power, 0.0, 1.05)
		return {"speed_mph": v / TGBallPhysics.MPS_PER_MPH, "vla": 0.5, "hla": accuracy * 2.0, "spin": 0.0, "axis": 0.0}
	var c: Array = SET[club]
	var p := clampf(power, 0.0, 1.12)
	var err := accuracy
	if p > 1.0 and rng != null:
		err += rng.randf_range(-1.0, 1.0) * (p - 1.0) * 4.0      # overswing costs control
	var speed: float = float(c[1]) * (0.16 + 0.84 * p)
	var vla: float = c[2]
	var bs: float = float(c[3]) * (1.0 + 0.45 * spin.y)
	var axis := err * 14.0 + spin.x * 10.0
	var hla := err * 3.2
	match lie:
		S.ROUGH:
			speed *= 0.93
			bs *= 0.55
		S.DEEP_ROUGH:
			speed *= 0.78
			bs *= 0.45
			vla += 2.0
		S.BUNKER:
			speed *= 0.92 if club == SAND_WEDGE else 0.70
			bs *= 0.7
			vla += 3.0 if club == SAND_WEDGE else 0.0
	return {"speed_mph": speed, "vla": vla, "hla": hla, "spin": bs, "axis": axis}

## Full-power carry (m) of each club on flat ground, simulated once.
func carry_at(club: int, power: float) -> float:
	if is_putter(club):
		return _putt_distance(power)
	if not _carry_tables.has(club):
		var arr := PackedFloat32Array()
		for p in POWERS:
			arr.append(_simulate(club, p))
		_carry_tables[club] = arr
	var t: PackedFloat32Array = _carry_tables[club]
	if power <= POWERS[0]:
		return t[0] * power / POWERS[0]
	for i in range(1, POWERS.size()):
		if power <= POWERS[i]:
			var f: float = (power - POWERS[i - 1]) / (POWERS[i] - POWERS[i - 1])
			return lerpf(t[i - 1], t[i], f)
	return t[t.size() - 1] * power

## Power needed to carry `dist` metres (putter: to roll `dist`).
func power_for(club: int, dist: float) -> float:
	var lo := 0.0
	var hi := 1.1
	for i in 18:
		var mid := (lo + hi) * 0.5
		if carry_at(club, mid) < dist:
			lo = mid
		else:
			hi = mid
	return (lo + hi) * 0.5

func full_carry(club: int) -> float:
	return carry_at(club, 1.0)

## Sensible default club for the distance and lie (players can change it).
func auto_club(dist: float, lie: int, on_tee: bool) -> int:
	if lie == S.GREEN or (lie == S.FRINGE and dist < 18.0):
		return PUTTER
	if lie == S.BUNKER and dist < 60.0:
		return SAND_WEDGE
	for i in range(SAND_WEDGE, -1, -1):
		if i == 0 and not on_tee:
			continue
		if full_carry(i) >= dist * 0.98:
			return i
	return 0 if on_tee else 1

func _simulate(club: int, power: float) -> float:
	var s := shot(club, power, 0.0, Vector2.ZERO, S.FAIRWAY)
	var sim := TGBallSim.new(null)
	sim.phys.configure_for_launch(s.speed_mph, s.vla, s.spin)
	var l := TGBallPhysics.launch(s.speed_mph, s.vla, 0.0, s.spin, 0.0, Vector3(0, 0, -1))
	sim.hit(Vector3(0, 0.05, 0), l[0], l[1], s.vla)
	while sim.state == TGBallPhysics.State.FLIGHT and sim.time < 15.0:
		sim._step(TGBallPhysics.DT)
	return Vector2(sim.pos.x, sim.pos.z).length()

class _FlatGreen:
	func height(_x: float, _z: float) -> float: return 0.0
	func normal(_x: float, _z: float) -> Vector3: return Vector3.UP
	func surface(_x: float, _z: float) -> int: return TGBallPhysics.Surface.GREEN
	func cup_position() -> Vector3: return Vector3(0, -10, 99999)

var _putt_table := PackedFloat32Array()

## Roll distance on a flat green, from the same simulation the game uses.
func _putt_distance(power: float) -> float:
	if _putt_table.is_empty():
		for p in PUTT_POWERS:
			var s := shot(PUTTER, p, 0.0, Vector2.ZERO, S.GREEN)
			var sim := TGBallSim.new(_FlatGreen.new())
			var l := TGBallPhysics.launch(s.speed_mph, 0.5, 0.0, 0.0, 0.0, Vector3(0, 0, -1))
			sim.hit(Vector3(0, TGBallPhysics.RADIUS, 0), l[0], l[1], 0.5)
			_putt_table.append(sim.run_to_rest().total_m)
	if power <= 0.0:
		return 0.0
	for i in range(1, PUTT_POWERS.size()):
		if power <= PUTT_POWERS[i]:
			return lerpf(_putt_table[i - 1], _putt_table[i], (power - PUTT_POWERS[i - 1]) / (PUTT_POWERS[i] - PUTT_POWERS[i - 1]))
	return _putt_table[_putt_table.size() - 1] * power
