class_name TGHoleGenerator
extends RefCounted
## Procedural golf hole -> TGHoleData. Same seed, same hole, on every device (multiplayer shares just the seed).
## Produces the compact description only (polygons, coarse elevation, tee, pin, vegetation seed); the detailed
## terrain is rebuilt from it by TGCourse, exactly as it would be for an imported real-world hole.

static func generate(seed_val: int, par := 4) -> TGHoleData:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	var h := TGHoleData.new()
	h.seed = seed_val
	h.id = seed_val % 100000
	h.par = par
	h.name = "Hole %d" % (seed_val % 1000)
	var length := rng.randf_range(330.0, 395.0) if par == 4 else (rng.randf_range(140.0, 185.0) if par == 3 else rng.randf_range(430.0, 480.0))
	# --- playing line (dogleg)
	var tee := Vector2(0, 0)
	var bend := rng.randf_range(-38.0, 38.0)
	var landing := Vector2(bend * 0.45, -length * 0.62)
	var green_c := Vector2(bend, -length)
	var spine := PackedVector2Array()
	var ctrl := [tee + Vector2(0, 40), tee, landing, green_c, green_c + (green_c - landing).normalized() * 40.0]
	for seg in range(1, 3):
		for i in 12:
			var t := i / 12.0
			spine.append(_catmull(ctrl[seg - 1], ctrl[seg], ctrl[seg + 1], ctrl[seg + 2], t))
	spine.append(green_c)
	h.spine = spine
	h.tee = tee
	# --- grid bounds around the playing line
	var minp := Vector2(1e9, 1e9)
	var maxp := Vector2(-1e9, -1e9)
	for p in spine:
		minp = minp.min(p)
		maxp = maxp.max(p)
	minp -= Vector2(120, 60)
	maxp += Vector2(120, 50)
	h.step = 4.0
	h.origin = minp
	h.nx = int(ceil((maxp.x - minp.x) / h.step)) + 1
	h.nz = int(ceil((maxp.y - minp.y) / h.step)) + 1
	# --- areas
	# fairway: a ribbon along the spine from ~85 m out to the green front, width breathing with noise
	var fw_start := 85.0
	var green_r := Vector2(rng.randf_range(15.0, 19.0), rng.randf_range(11.5, 14.5))
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	var dist := 0.0
	var noise := FastNoiseLite.new()
	noise.seed = seed_val
	noise.frequency = 0.02
	for i in spine.size():
		if i > 0:
			dist += spine[i].distance_to(spine[i - 1])
		if dist < fw_start or spine[i].distance_to(green_c) < green_r.y + 4.0:
			continue
		var tangent := (spine[mini(i + 1, spine.size() - 1)] - spine[maxi(i - 1, 0)]).normalized()
		var nrm := Vector2(-tangent.y, tangent.x)
		var w := 15.0 + 4.0 * noise.get_noise_1d(dist) + 3.0 * sin(dist * 0.03)
		left.append(spine[i] + nrm * (w + 2.0 * noise.get_noise_1d(dist + 500.0)))
		right.append(spine[i] - nrm * (w + 2.0 * noise.get_noise_1d(dist + 900.0)))
	var fw := PackedVector2Array()
	fw.append_array(_round_cap(right[0], left[0], true))
	fw.append_array(left)
	fw.append_array(_round_cap(left[left.size() - 1], right[right.size() - 1], false))
	for i in range(right.size() - 1, -1, -1):
		fw.append(right[i])
	h.areas.append({"kind": TGHoleData.AREA_FAIRWAY, "pts": _smooth(fw, 2)})
	# green: wobbly ellipse rotated to the approach
	var appr := (green_c - landing).normalized()
	var grot := appr.angle() + PI / 2.0
	var green := _blob(green_c, green_r, grot, rng, 0.10, 48)
	h.areas.append({"kind": TGHoleData.AREA_GREEN, "pts": green})
	# tee box
	var tdir := (landing - tee).normalized()
	var tn := Vector2(-tdir.y, tdir.x)
	h.areas.append({"kind": TGHoleData.AREA_TEE, "pts": PackedVector2Array([tee - tdir * 9 + tn * 5, tee + tdir * 9 + tn * 5, tee + tdir * 9 - tn * 5, tee - tdir * 9 - tn * 5])})
	# bunkers: two guarding the green, one at the corner of the dogleg
	var gn := Vector2(-appr.y, appr.x)
	for side: float in [-1.0, 1.0]:
		if rng.randf() < 0.85:
			var off := appr * rng.randf_range(-6.0, 4.0) + gn * side * (green_r.x + rng.randf_range(4.0, 7.0))
			h.areas.append({"kind": TGHoleData.AREA_BUNKER, "pts": _blob(green_c + off, Vector2(rng.randf_range(5.0, 8.0), rng.randf_range(3.0, 4.5)), grot + rng.randf_range(-0.4, 0.4), rng, 0.25, 24)})
	var corner_side := -1.0 if bend > 0 else 1.0
	var fb := landing + Vector2(-(landing - tee).normalized().y, (landing - tee).normalized().x) * corner_side * rng.randf_range(16.0, 22.0)
	h.areas.append({"kind": TGHoleData.AREA_BUNKER, "pts": _blob(fb, Vector2(rng.randf_range(7.0, 10.0), rng.randf_range(4.0, 5.5)), (landing - tee).angle(), rng, 0.2, 24)})
	# water: a pond on the outside of the dogleg short of the landing area
	var pond_c := tee.lerp(landing, rng.randf_range(0.55, 0.75)) + Vector2(-(landing - tee).normalized().y, (landing - tee).normalized().x) * -corner_side * rng.randf_range(32.0, 40.0)
	var pond := _blob(pond_c, Vector2(rng.randf_range(16.0, 24.0), rng.randf_range(10.0, 14.0)), (landing - tee).angle() + rng.randf_range(-0.3, 0.3), rng, 0.15, 36)
	h.areas.append({"kind": TGHoleData.AREA_WATER, "pts": pond})
	# pin: inside the green, away from the edge
	h.pin = green_c + appr * rng.randf_range(-4.0, 4.0) + gn * rng.randf_range(-5.0, 5.0)
	# --- elevation (coarse; greens/bunkers/tees are shaped at rebuild time)
	var elev := FastNoiseLite.new()
	elev.seed = seed_val + 17
	elev.frequency = 0.006
	elev.fractal_octaves = 3
	var tilt := Vector2(rng.randf_range(-0.02, 0.02), rng.randf_range(-0.03, 0.01))
	h.heights.resize(h.nx * h.nz)
	for iz in h.nz:
		for ix in h.nx:
			var p := h.origin + Vector2(ix, iz) * h.step
			var d := _dist_to_polyline(p, spine)
			var hills := elev.get_noise_2dv(p) * 9.0
			# the playing corridor sits in a gentle valley; the surrounds rise into banks
			var corridor := -2.5 * exp(-d * d / (2.0 * 35.0 * 35.0)) + 0.012 * maxf(d - 45.0, 0.0) * 6.0
			var hh := hills * (0.35 + 0.65 * clampf((d - 15.0) / 60.0, 0.0, 1.0)) + corridor + p.dot(tilt)
			h.heights[iz * h.nx + ix] = hh
	# pond surface: just below the lowest bank around it
	var lowest := 1e9
	for i in pond.size():
		lowest = minf(lowest, _sample(h, pond[i]))
	h.water_level = lowest - 0.35
	h.wind_dir_deg = rng.randf_range(0.0, 360.0)
	h.wind_speed = rng.randf_range(0.0, 7.0)
	h.tree_seed = rng.randi()
	h.tree_density = 1.0
	return h

static func _sample(h: TGHoleData, p: Vector2) -> float:
	var g := (p - h.origin) / h.step
	var x0 := int(floor(g.x))
	var z0 := int(floor(g.y))
	var fx := g.x - x0
	var fz := g.y - z0
	return lerpf(lerpf(h.height_at_sample(x0, z0), h.height_at_sample(x0 + 1, z0), fx),
		lerpf(h.height_at_sample(x0, z0 + 1), h.height_at_sample(x0 + 1, z0 + 1), fx), fz)

static func _catmull(p0: Vector2, p1: Vector2, p2: Vector2, p3: Vector2, t: float) -> Vector2:
	var t2 := t * t
	var t3 := t2 * t
	return 0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3)

static func _round_cap(a: Vector2, b: Vector2, start: bool) -> PackedVector2Array:
	var c := (a + b) * 0.5
	var r := a.distance_to(b) * 0.5
	var ang0 := (a - c).angle()
	var out := PackedVector2Array()
	for i in range(1, 8):
		var ang := ang0 + PI * i / 8.0 * (-1.0 if start else -1.0)
		out.append(c + Vector2(cos(ang), sin(ang)) * r)
	return out

static func _blob(c: Vector2, r: Vector2, rot: float, rng: RandomNumberGenerator, wobble: float, n: int) -> PackedVector2Array:
	var ph := [rng.randf() * TAU, rng.randf() * TAU, rng.randf() * TAU]
	var pts := PackedVector2Array()
	for i in n:
		var a := TAU * i / n
		var k := 1.0 + wobble * (0.6 * sin(2.0 * a + ph[0]) + 0.3 * sin(3.0 * a + ph[1]) + 0.2 * sin(5.0 * a + ph[2]))
		pts.append(c + Vector2(cos(a) * r.x, sin(a) * r.y).rotated(rot) * k)
	return pts

static func _smooth(pts: PackedVector2Array, passes: int) -> PackedVector2Array:
	var p := pts
	for k in passes:
		var q := PackedVector2Array()
		for i in p.size():
			q.append((p[(i - 1 + p.size()) % p.size()] + p[i] * 2.0 + p[(i + 1) % p.size()]) * 0.25)
		p = q
	return p

static func _dist_to_polyline(p: Vector2, line: PackedVector2Array) -> float:
	var best := 1e9
	for i in line.size() - 1:
		best = minf(best, p.distance_to(Geometry2D.get_closest_point_to_segment(p, line[i], line[i + 1])))
	return best
