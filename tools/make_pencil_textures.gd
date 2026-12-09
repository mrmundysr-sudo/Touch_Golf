extends SceneTree
## Generates assets/textures/pencil_strokes.png: one tileable 256 px texture, four layers in RGBA:
##   R = mid-tone hatching (one direction), G = cross-hatching (second direction), B = short grass strokes,
##   A = paper grain. Shaders sample it with mipmaps (strokes fade into tone in the distance, no shimmering).
## Placeholder for the studio's scanned graphite / colored-pencil textures: same layout, drop-in replacement.
##   godot --headless --path . -s tools/make_pencil_textures.gd

const N := 256

func _init() -> void:
	var img := Image.create(N, N, false, Image.FORMAT_RGBA8)
	var r := PackedFloat32Array()
	r.resize(N * N)
	var g := r.duplicate()
	var b := r.duplicate()
	var rng := RandomNumberGenerator.new()
	rng.seed = 1234
	_strokes(r, rng, Vector2(1.0, 0.35).normalized(), 10.0, 1.1, 0.85)
	_strokes(g, rng, Vector2(-0.3, 1.0).normalized(), 9.0, 1.0, 0.8)
	_grass(b, rng)
	var noise := FastNoiseLite.new()
	noise.seed = 7
	noise.frequency = 0.05
	for y in N:
		for x in N:
			var i := y * N + x
			# tileable paper grain: 4-corner blend of noise
			var fx := float(x) / N
			var fy := float(y) / N
			var a := noise.get_noise_2d(x, y) * (1 - fx) * (1 - fy) + noise.get_noise_2d(x - N, y) * fx * (1 - fy) \
				+ noise.get_noise_2d(x, y - N) * (1 - fx) * fy + noise.get_noise_2d(x - N, y - N) * fx * fy
			var grain := clampf(0.5 + a * 0.6 + (rng.randf() - 0.5) * 0.25, 0.0, 1.0)
			img.set_pixel(x, y, Color(clampf(r[i], 0, 1), clampf(g[i], 0, 1), clampf(b[i], 0, 1), grain))
	DirAccess.make_dir_recursive_absolute("res://assets/textures")
	img.save_png("res://assets/textures/pencil_strokes.png")
	print("wrote assets/textures/pencil_strokes.png")
	quit()

## Parallel pencil strokes across the tile (wrapping), each with wobble, varying pressure and small gaps.
func _strokes(buf: PackedFloat32Array, rng: RandomNumberGenerator, dir: Vector2, spacing: float, width: float, strength: float) -> void:
	var nrm := Vector2(-dir.y, dir.x)
	var count := int(N * 1.6 / spacing)
	for k in count:
		var off := (k - count * 0.5) * spacing + rng.randf_range(-2.0, 2.0)
		var press := rng.randf_range(0.55, 1.0) * strength
		var phase := rng.randf() * TAU
		var t := -N * 1.0
		while t < N * 1.0:
			var p := dir * t + nrm * (off + sin(t * 0.05 + phase) * 1.2) + Vector2(N, N) * 0.5
			if rng.randf() < 0.015:
				t += rng.randf_range(4.0, 12.0)      # lifted pencil: a gap
				continue
			_dot(buf, p, width, press * rng.randf_range(0.8, 1.0))
			t += 0.5

func _grass(buf: PackedFloat32Array, rng: RandomNumberGenerator) -> void:
	for k in 900:
		var base := Vector2(rng.randf() * N, rng.randf() * N)
		var ang := deg_to_rad(rng.randf_range(-25.0, 25.0)) - PI / 2.0
		var length := rng.randf_range(4.0, 9.0)
		var s := 0.0
		while s < length:
			_dot(buf, base + Vector2.from_angle(ang) * s, 0.6, (1.0 - s / length) * rng.randf_range(0.5, 0.9))
			s += 0.5

func _dot(buf: PackedFloat32Array, p: Vector2, w: float, v: float) -> void:
	var x0 := int(floor(p.x - w - 1))
	var y0 := int(floor(p.y - w - 1))
	for y in range(y0, y0 + int(2 * w + 3)):
		for x in range(x0, x0 + int(2 * w + 3)):
			var d := Vector2(x + 0.5, y + 0.5).distance_to(p)
			var a := clampf(w + 0.5 - d, 0.0, 1.0) * v
			if a <= 0.0:
				continue
			var i := posmod(y, N) * N + posmod(x, N)
			buf[i] = maxf(buf[i], a)
