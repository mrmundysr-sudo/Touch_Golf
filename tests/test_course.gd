extends SceneTree
## Course data: deterministic generation, compact encoding, lossless-enough decoding, rebuild time, sanity of the
## rebuilt hole (tee on tee box, pin on green, water and bunkers present, trees placed off the fairway).
##   godot --headless --path . -s tests/test_course.gd

var failed := 0
var passed := 0

func check(c: bool, name: String, detail := "") -> void:
	if c:
		passed += 1
		print("PASS ", name, "  ", detail)
	else:
		failed += 1
		print("FAIL ", name, "  ", detail)

func _init() -> void:
	var S := TGBallPhysics.Surface
	var t := Time.get_ticks_usec()
	var a := TGHoleGenerator.generate(4242)
	var gen_ms := (Time.get_ticks_usec() - t) / 1000.0
	var b := TGHoleGenerator.generate(4242)
	var ea := a.encode()
	check(ea == b.encode(), "same seed -> identical hole", "%d bytes" % ea.size())
	check(TGHoleGenerator.generate(4243).encode() != ea, "different seed -> different hole")
	check(ea.size() < 16000, "hole data is compact", "%d bytes (%.1f KB)" % [ea.size(), ea.size() / 1024.0])
	var d := TGHoleData.decode(ea)
	var max_err := 0.0
	for i in a.heights.size():
		max_err = maxf(max_err, absf(a.heights[i] - d.heights[i]))
	check(d != null and d.nx == a.nx and max_err < 0.006 and d.areas.size() == a.areas.size(), "decode round trip", "max height error %.4f m" % max_err)
	check(d.encode() == ea, "re-encoding the decoded hole gives identical bytes")
	t = Time.get_ticks_usec()
	var c := TGCourse.new(d)
	var build_ms := (Time.get_ticks_usec() - t) / 1000.0
	print("generate %.1f ms, rebuild %.1f ms %s, grid %dx%d surf, %dx%d height, %d trees" % [gen_ms, build_ms, c.build_ms, c.snx, c.snz, c.hnx, c.hnz, c.trees.size()])
	check(c.surface(d.tee.x, d.tee.y) == S.TEE, "tee sits on the tee box")
	check(c.surface(d.pin.x, d.pin.y) == S.GREEN, "pin is on the green")
	var counts := {}
	for v in c.surf:
		counts[v] = counts.get(v, 0) + 1
	print("surface cells: ", counts)
	check(counts.get(S.WATER, 0) > 200 and counts.get(S.BUNKER, 0) > 50 and counts.get(S.FAIRWAY, 0) > 3000, "fairway, bunkers and water present")
	var bad := 0
	for tr in c.trees:
		var s := c.surface(tr[0].x, tr[0].z)
		if s != S.ROUGH and s != S.DEEP_ROUGH:
			bad += 1
	check(c.trees.size() > 60 and bad == 0, "trees placed only in the rough", "%d trees" % c.trees.size())
	var g := c.normal(d.pin.x, d.pin.y)
	check(g.y > 0.99, "green is gently sloped (putting surface)", "normal.y %.4f" % g.y)
	var wl_ok := c.height(_pond_center(d).x, _pond_center(d).y) < d.water_level
	check(wl_ok, "pond bed lies below the water surface")
	check(build_ms < 4000.0, "rebuild fast enough for a loading screen", "%.0f ms" % build_ms)
	# several seeds rebuild cleanly
	var sizes := []
	for s in [1, 7, 99, 2024, 31337]:
		var hh := TGHoleGenerator.generate(s)
		var cc := TGCourse.new(hh)
		sizes.append(hh.encode().size())
		check(cc.surface(hh.pin.x, hh.pin.y) == S.GREEN and cc.surface(hh.tee.x, hh.tee.y) == S.TEE, "seed %d playable" % s)
	print("encoded sizes: ", sizes)
	print("TOTAL: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)

func _pond_center(d: TGHoleData) -> Vector2:
	for a in d.areas:
		if a.kind == TGHoleData.AREA_WATER:
			return TGCourse._centroid(a.pts)
	return Vector2.ZERO
