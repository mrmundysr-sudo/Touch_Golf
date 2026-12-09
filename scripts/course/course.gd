class_name TGCourse
extends RefCounted
## Runtime course rebuilt from TGHoleData: a 1 m surface map (physics + shader), a 2 m height field shaped for greens,
## tees, bunkers and pond banks, and the vegetation layout from the tree seed. Answers the ball simulator's queries.

const S := TGBallPhysics.Surface
const SURF_RES := 1.0          # metres per surface texel
const H_RES := 2.0             # metres per height sample (render mesh + physics share this grid)
const FRINGE_W := 1.6
const DEEP_ROUGH_DIST := 52.0

var data: TGHoleData
var origin := Vector2.ZERO
var snx := 0
var snz := 0
var surf := PackedByteArray()          # surface ids, snx * snz
var hnx := 0
var hnz := 0
var h := PackedFloat32Array()          # heights, hnx * hnz
var trees: Array = []                  # [pos: Vector3, trunk_r, canopy_c: Vector3, canopy_r, kind, scale]
var _tree_hash := {}
var cup := Vector3.ZERO
var build_ms := {}

func _init(d: TGHoleData) -> void:
	data = d
	var t := Time.get_ticks_usec()
	origin = d.origin
	var size := d.size_m()
	snx = int(size.x / SURF_RES) + 1
	snz = int(size.y / SURF_RES) + 1
	hnx = int(size.x / H_RES) + 1
	hnz = int(size.y / H_RES) + 1
	_build_surfaces()
	build_ms["surfaces"] = (Time.get_ticks_usec() - t) / 1000.0
	t = Time.get_ticks_usec()
	_build_heights()
	build_ms["heights"] = (Time.get_ticks_usec() - t) / 1000.0
	t = Time.get_ticks_usec()
	_build_trees()
	build_ms["trees"] = (Time.get_ticks_usec() - t) / 1000.0
	cup = Vector3(d.pin.x, height(d.pin.x, d.pin.y), d.pin.y)

# ------------------------------------------------------------------ queries used by TGBallSim
func height(x: float, z: float) -> float:
	var gx := (x - origin.x) / H_RES
	var gz := (z - origin.y) / H_RES
	var x0 := clampi(int(floor(gx)), 0, hnx - 2)
	var z0 := clampi(int(floor(gz)), 0, hnz - 2)
	var fx := clampf(gx - x0, 0.0, 1.0)
	var fz := clampf(gz - z0, 0.0, 1.0)
	var i := z0 * hnx + x0
	return lerpf(lerpf(h[i], h[i + 1], fx), lerpf(h[i + hnx], h[i + hnx + 1], fx), fz)

func normal(x: float, z: float) -> Vector3:
	var e := 0.5
	var dx := height(x + e, z) - height(x - e, z)
	var dz := height(x, z + e) - height(x, z - e)
	return Vector3(-dx, 2.0 * e, -dz).normalized()

func surface(x: float, z: float) -> int:
	var ix := int((x - origin.x) / SURF_RES + 0.5)
	var iz := int((z - origin.y) / SURF_RES + 0.5)
	if ix < 0 or iz < 0 or ix >= snx or iz >= snz:
		return S.DEEP_ROUGH
	return surf[iz * snx + ix]

func in_bounds(x: float, z: float) -> bool:
	return x > origin.x + 2 and z > origin.y + 2 and x < origin.x + (snx - 3) * SURF_RES and z < origin.y + (snz - 3) * SURF_RES

func cup_position() -> Vector3:
	return cup

func trees_near(p: Vector3, _r: float) -> Array:
	var key := Vector2i(floori(p.x / 16.0), floori(p.z / 16.0))
	var out := []
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			out.append_array(_tree_hash.get(key + Vector2i(dx, dz), []))
	return out

# ------------------------------------------------------------------ surfaces
func _build_surfaces() -> void:
	surf.resize(snx * snz)
	# rough everywhere, deep rough far from the playing line (decided on a coarse grid, then expanded)
	surf.fill(S.ROUGH)
	var step := 8
	for cz in range(0, snz, step):
		for cx in range(0, snx, step):
			var p := origin + Vector2(cx + step * 0.5, cz + step * 0.5) * SURF_RES
			if TGHoleGenerator._dist_to_polyline(p, data.spine) > DEEP_ROUGH_DIST:
				for z in range(cz, mini(cz + step, snz)):
					for x in range(cx, mini(cx + step, snx)):
						surf[z * snx + x] = S.DEEP_ROUGH
	var order := [TGHoleData.AREA_FAIRWAY, TGHoleData.AREA_TEE, TGHoleData.AREA_GREEN, TGHoleData.AREA_BUNKER, TGHoleData.AREA_WATER]
	for kind in order:
		for a in data.areas:
			if a.kind != kind:
				continue
			if kind == TGHoleData.AREA_GREEN:
				var grown := Geometry2D.offset_polygon(a.pts, FRINGE_W)
				if grown.size() > 0:
					_fill(grown[0], S.FRINGE)
			_fill(a.pts, _surface_for(kind))

static func _surface_for(kind: int) -> int:
	match kind:
		TGHoleData.AREA_FAIRWAY: return S.FAIRWAY
		TGHoleData.AREA_GREEN: return S.GREEN
		TGHoleData.AREA_TEE: return S.TEE
		TGHoleData.AREA_BUNKER: return S.BUNKER
		TGHoleData.AREA_WATER: return S.WATER
	return S.ROUGH

## Scan-line polygon fill into the surface grid.
func _fill(pts: PackedVector2Array, value: int) -> void:
	var n := pts.size()
	var zmin := 1e9
	var zmax := -1e9
	for p in pts:
		zmin = minf(zmin, p.y)
		zmax = maxf(zmax, p.y)
	var iz0 := clampi(int(ceil((zmin - origin.y) / SURF_RES)), 0, snz - 1)
	var iz1 := clampi(int(floor((zmax - origin.y) / SURF_RES)), 0, snz - 1)
	for iz in range(iz0, iz1 + 1):
		var z := origin.y + iz * SURF_RES
		var xs := PackedFloat32Array()
		for i in n:
			var a := pts[i]
			var b := pts[(i + 1) % n]
			if (a.y <= z and b.y > z) or (b.y <= z and a.y > z):
				xs.append(a.x + (z - a.y) / (b.y - a.y) * (b.x - a.x))
		xs.sort()
		for k in range(0, xs.size() - 1, 2):
			var ix0 := clampi(int(ceil((xs[k] - origin.x) / SURF_RES)), 0, snx - 1)
			var ix1 := clampi(int(floor((xs[k + 1] - origin.x) / SURF_RES)), 0, snx - 1)
			var row := iz * snx
			for ix in range(ix0, ix1 + 1):
				surf[row + ix] = value

# ------------------------------------------------------------------ heights
func _coarse(p: Vector2) -> float:
	# Catmull-Rom (bicubic) upsampling of the coarse grid: smooth slopes without visible 4 m facets
	var g := (p - data.origin) / data.step
	var x0 := int(floor(g.x))
	var z0 := int(floor(g.y))
	var fx := g.x - x0
	var fz := g.y - z0
	var col := PackedFloat32Array()
	for j in range(-1, 3):
		var r0 := data.height_at_sample(x0 - 1, z0 + j)
		var r1 := data.height_at_sample(x0, z0 + j)
		var r2 := data.height_at_sample(x0 + 1, z0 + j)
		var r3 := data.height_at_sample(x0 + 2, z0 + j)
		col.append(_cr(r0, r1, r2, r3, fx))
	return _cr(col[0], col[1], col[2], col[3], fz)

static func _cr(a: float, b: float, c: float, d: float, t: float) -> float:
	return b + 0.5 * t * (c - a + t * (2.0 * a - 5.0 * b + 4.0 * c - d + t * (3.0 * (b - c) + d - a)))

func _build_heights() -> void:
	h.resize(hnx * hnz)
	for iz in hnz:
		for ix in hnx:
			h[iz * hnx + ix] = _coarse(origin + Vector2(ix, iz) * H_RES)
	var rng := RandomNumberGenerator.new()
	rng.seed = data.seed + 99
	var micro := FastNoiseLite.new()
	micro.seed = data.seed + 5
	micro.frequency = 0.07
	for a in data.areas:
		match int(a.kind):
			TGHoleData.AREA_GREEN:
				var c := _centroid(a.pts)
				var base := _coarse(c) + 0.35
				var tilt := Vector2(rng.randf_range(-0.018, 0.018), rng.randf_range(0.004, 0.022))   # back-to-front slope
				_shape(a.pts, 7.0, func(p: Vector2, inside_d: float, orig: float) -> float:
					var target := base + (p - c).dot(tilt) + micro.get_noise_2dv(p) * 0.22
					var w := clampf(1.0 + inside_d / 7.0, 0.0, 1.0)   # 1 inside, fades to 0 over 7 m outside
					w = w * w * (3.0 - 2.0 * w)
					return lerpf(orig, target, w))
			TGHoleData.AREA_TEE:
				var c := _centroid(a.pts)
				var top := _coarse(c) + 0.6
				_shape(a.pts, 4.0, func(_p: Vector2, inside_d: float, orig: float) -> float:
					var w := clampf(1.0 + inside_d / 4.0, 0.0, 1.0)
					return lerpf(orig, top, w * w * (3.0 - 2.0 * w)))
			TGHoleData.AREA_BUNKER:
				_shape(a.pts, 1.5, func(_p: Vector2, inside_d: float, orig: float) -> float:
					if inside_d >= 0.0:
						return orig - 0.75 * smoothstep(0.0, 2.2, inside_d) + 0.05
					return orig + 0.25 * (1.0 - smoothstep(0.0, 1.5, -inside_d)))   # raised lip
			TGHoleData.AREA_WATER:
				var wl := data.water_level
				_shape(a.pts, 5.0, func(_p: Vector2, inside_d: float, orig: float) -> float:
					if inside_d >= 0.0:
						return minf(orig, wl - 0.25 - 1.4 * smoothstep(0.0, 6.0, inside_d))
					var bank := lerpf(wl + 0.15, orig, smoothstep(0.0, 5.0, -inside_d))
					return minf(orig, bank) if orig > wl else orig)

## Reshape heights near a polygon. f(point, signed distance (+ inside, - outside), original height) -> new height.
func _shape(pts: PackedVector2Array, margin: float, f: Callable) -> void:
	var lo := Vector2(1e9, 1e9)
	var hi := Vector2(-1e9, -1e9)
	for p in pts:
		lo = lo.min(p)
		hi = hi.max(p)
	lo -= Vector2(margin, margin)
	hi += Vector2(margin, margin)
	var ix0 := clampi(int(floor((lo.x - origin.x) / H_RES)), 0, hnx - 1)
	var ix1 := clampi(int(ceil((hi.x - origin.x) / H_RES)), 0, hnx - 1)
	var iz0 := clampi(int(floor((lo.y - origin.y) / H_RES)), 0, hnz - 1)
	var iz1 := clampi(int(ceil((hi.y - origin.y) / H_RES)), 0, hnz - 1)
	for iz in range(iz0, iz1 + 1):
		for ix in range(ix0, ix1 + 1):
			var p := origin + Vector2(ix, iz) * H_RES
			var inside := Geometry2D.is_point_in_polygon(p, pts)
			var d := TGHoleGenerator._dist_to_polyline(p, pts)
			d = minf(d, p.distance_to(Geometry2D.get_closest_point_to_segment(p, pts[pts.size() - 1], pts[0])))
			var sd := d if inside else -d
			if sd < -margin:
				continue
			var i := iz * hnx + ix
			h[i] = f.call(p, sd, h[i])

static func _centroid(pts: PackedVector2Array) -> Vector2:
	var c := Vector2.ZERO
	for p in pts:
		c += p
	return c / pts.size()

# ------------------------------------------------------------------ vegetation
func _build_trees() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = data.tree_seed
	var cluster := FastNoiseLite.new()
	cluster.seed = data.tree_seed
	cluster.frequency = 0.025
	var sp := 9.0
	var size := data.size_m()
	var tee3 := Vector2(data.tee.x, data.tee.y)
	var z := origin.y + 4.0
	while z < origin.y + size.y - 4.0:
		var x := origin.x + 4.0
		while x < origin.x + size.x - 4.0:
			var p := Vector2(x + rng.randf_range(-sp * 0.45, sp * 0.45), z + rng.randf_range(-sp * 0.45, sp * 0.45))
			x += sp
			var s := surface(p.x, p.y)
			if s != S.ROUGH and s != S.DEEP_ROUGH:
				continue
			if _near_playing_surface(p, 7.0):
				continue
			if p.distance_to(tee3) < 22.0 or p.distance_to(data.pin) < 30.0:
				continue
			var d := TGHoleGenerator._dist_to_polyline(p, data.spine)
			var want := (cluster.get_noise_2dv(p) + 0.35) * clampf((d - 18.0) / 30.0, 0.0, 1.0) * data.tree_density
			if rng.randf() > want:
				continue
			var kind: int = data.tree_kinds[rng.randi() % data.tree_kinds.size()]
			var scale := rng.randf_range(0.8, 1.35)
			var gy := height(p.x, p.y)
			var trunk_r := 0.25 * scale
			var crown_h := (6.5 if kind == 0 else (8.0 if kind == 1 else 1.4)) * scale
			var crown_r := (3.6 if kind == 0 else (2.6 if kind == 1 else 1.6)) * scale
			var t := [Vector3(p.x, gy, p.y), trunk_r if kind != 2 else 0.0, Vector3(p.x, gy + crown_h, p.y), crown_r, kind, scale]
			trees.append(t)
			var key := Vector2i(floori(p.x / 16.0), floori(p.y / 16.0))
			if not _tree_hash.has(key):
				_tree_hash[key] = []
			_tree_hash[key].append(t)
		z += sp

func _near_playing_surface(p: Vector2, r: float) -> bool:
	for a in [0.0, 1.05, 2.1, 3.14, 4.19, 5.24]:
		for rr in [r * 0.5, r]:
			var s := surface(p.x + cos(a) * rr, p.y + sin(a) * rr)
			if s == S.FAIRWAY or s == S.GREEN or s == S.FRINGE or s == S.TEE or s == S.BUNKER or s == S.WATER:
				return true
	return false

# ------------------------------------------------------------------ helpers for the game
func surface_image() -> Image:
	return Image.create_from_data(snx, snz, false, Image.FORMAT_R8, surf)

## Blend mask for the terrain shader, one linear-filtered sample per pixel:
## R = fairway/tee, G = green, B = bunker, A = deep rough (fringe, rough and water are what is left).
func mask_image() -> Image:
	var data := PackedByteArray()
	data.resize(snx * snz * 4)
	for i in snx * snz:
		var s: int = surf[i]
		var o := i * 4
		data[o] = 255 if (s == S.FAIRWAY or s == S.TEE) else 0
		data[o + 1] = 255 if s == S.GREEN else (110 if s == S.FRINGE else 0)
		data[o + 2] = 255 if s == S.BUNKER else 0
		data[o + 3] = 255 if s == S.DEEP_ROUGH else (128 if s == S.WATER else 0)
	var img := Image.create_from_data(snx, snz, false, Image.FORMAT_RGBA8, data)
	return img

## Distance (metres) along the ground from p to the cup.
func distance_to_pin(p: Vector3) -> float:
	return Vector2(p.x - cup.x, p.z - cup.z).length()
