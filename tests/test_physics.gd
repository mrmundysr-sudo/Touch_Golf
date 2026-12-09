extends SceneTree
## Physics port validation: the same launch data as OpenFairway's own benchmark (upstream assets/data/*.json),
## run on flat fairway through our GDScript port, compared with upstream's results (run_benchmarks.gd, C#,
## commit 4f3e11be, measured on this machine: docs/evaluation/logs/11_openfairway_benchmark.log).
##   godot --headless --path . -s tests/test_physics.gd

class Flat:
	var surf := TGBallPhysics.Surface.FAIRWAY
	func height(_x: float, _z: float) -> float: return 0.0
	func normal(_x: float, _z: float) -> Vector3: return Vector3.UP
	func surface(_x: float, _z: float) -> int: return surf
	func cup_position() -> Vector3: return Vector3(0, 0, 99999)

# name: [speed mph, vla, hla, total spin, axis, upstream carry yd, upstream total yd]
const SHOTS := {
	"Drive": [150.0, 12.5, 1.5, 2335.0, -9.9, 248.1, 260.6],
	"Wood Low": [114.46, 6.95, -0.63, 1932.5, -1.42, 123.9, 180.9],
	"Wedge": [66.4, 23.2, -1.4, 6449.0, 7.1, 72.1, 88.2],
	"Mid Iron": [93.9, 22.9, -2.6, 5375.0, 2.0, 125.3, 135.9],
	"Checked": [75.05, 38.5, 1.35, 10700.8, 5.74, 75.5, 77.0],
	"Flop": [68.05, 45.0, 0.45, 12000.0, 0.84, 61.6, 61.9],
	"Bump": [78.27, 5.57, -0.85, 1850.1, 2.31, 37.3, 87.2],
	"Chip": [24.68, 17.94, 20.35, 3203.9, 0.0, 7.8, 17.1],
}

var failed := 0
var passed := 0

func check(c: bool, name: String, detail := "") -> void:
	if c:
		passed += 1
		print("PASS ", name, "  ", detail)
	else:
		failed += 1
		print("FAIL ", name, "  ", detail)

func sim(course, speed, vla, hla, spin, axis, wind := Vector3.ZERO) -> Dictionary:
	var s := TGBallSim.new(course)
	s.phys.wind = wind
	s.phys.configure_for_launch(speed, vla, spin)
	var l := TGBallPhysics.launch(speed, vla, hla, spin, axis, Vector3(1, 0, 0))
	s.hit(Vector3(0, TGBallPhysics.RADIUS + 0.02, 0), l[0], l[1], vla)
	return s.run_to_rest()

func _init() -> void:
	var flat := Flat.new()
	print("%-9s | %8s %8s | %8s %8s | %6s %6s" % ["shot", "carry", "upstrm", "total", "upstrm", "dCarry", "dTotal"])
	var t0 := Time.get_ticks_usec()
	var n := 0
	for k in SHOTS:
		var d: Array = SHOTS[k]
		var r := sim(flat, d[0], d[1], d[2], d[3], d[4])
		n += 1
		var c: float = r.carry_m * TGBallPhysics.YARDS_PER_METER
		var t: float = r.total_m * TGBallPhysics.YARDS_PER_METER
		var dc: float = (c - d[5]) / d[5] * 100.0
		var dt: float = (t - d[6]) / d[6] * 100.0
		print("%-9s | %8.1f %8.1f | %8.1f %8.1f | %+5.1f%% %+5.1f%%" % [k, c, d[5], t, d[6], dc, dt])
		# carry is the aerodynamic model: hold it close. Roll-out depends on the ground model: allow more.
		check(absf(dc) < 6.0 or absf(c - d[5]) < 3.0, "%s carry within 6%% of upstream" % k, "%.1f vs %.1f" % [c, d[5]])
		check(absf(dt) < 15.0 or absf(t - d[6]) < 6.0, "%s total within 15%% of upstream" % k, "%.1f vs %.1f" % [t, d[6]])
	var us := float(Time.get_ticks_usec() - t0) / n
	print("GDSCRIPT_SIM_MS_PER_SHOT=%.1f" % (us / 1000.0))
	# behaviour checks
	var straight := sim(flat, 150.0, 12.5, 0.0, 2600.0, 0.0)
	var slice := sim(flat, 150.0, 12.5, 0.0, 2600.0, 15.0)
	check(slice.pos.z > 15.0, "positive spin axis curves the ball right", "lateral %.1f m" % slice.pos.z)
	var head := sim(flat, 150.0, 12.5, 0.0, 2600.0, 0.0, Vector3(-8, 0, 0))
	var tail := sim(flat, 150.0, 12.5, 0.0, 2600.0, 0.0, Vector3(8, 0, 0))
	check(head.carry_m < straight.carry_m - 10.0 and tail.carry_m > straight.carry_m + 5.0, "head wind shortens, tail wind lengthens",
		"%.0f / %.0f / %.0f m" % [head.carry_m, straight.carry_m, tail.carry_m])
	flat.surf = TGBallPhysics.Surface.ROUGH
	var rough := sim(flat, 150.0, 12.5, 0.0, 2600.0, 0.0)
	check(rough.total_m - rough.carry_m < straight.total_m - straight.carry_m, "rough kills roll-out",
		"roll %.1f vs %.1f m" % [rough.total_m - rough.carry_m, straight.total_m - straight.carry_m])
	flat.surf = TGBallPhysics.Surface.BUNKER
	var sand := sim(flat, 100.0, 20.0, 0.0, 7000.0, 0.0)
	check(sand.total_m - sand.carry_m < 3.0, "bunker landing stops the ball", "roll %.1f m" % (sand.total_m - sand.carry_m))
	flat.surf = TGBallPhysics.Surface.GREEN
	var putt := TGBallSim.new(flat)
	putt.hit(Vector3(0, TGBallPhysics.RADIUS, 0), Vector3(3.0, 0, 0), Vector3.ZERO, 0.0)
	var pr := putt.run_to_rest()
	check(pr.total_m > 4.0 and pr.total_m < 20.0, "3 m/s putt rolls a plausible distance on the green", "%.1f m" % pr.total_m)
	print("TOTAL: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)
