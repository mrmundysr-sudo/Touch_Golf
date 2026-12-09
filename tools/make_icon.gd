extends SceneTree
## Placeholder app icon (paper disc, pencil-green hill, red flag). Replaced by the studio's artwork later.
func _init() -> void:
	var n := 256
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var c := Vector2(n, n) * 0.5
	for y in n:
		for x in n:
			var p := Vector2(x + 0.5, y + 0.5)
			var d := p.distance_to(c)
			var col := Color(0, 0, 0, 0)
			if d < 122:
				col = Color(0.97, 0.94, 0.86)
				if y > 150 + 18 * sin(x * 0.03):
					col = Color(0.52, 0.70, 0.36)
				if d > 114:
					col = Color(0.2, 0.17, 0.14)
			img.set_pixel(x, y, col)
	for y in range(60, 168):
		for x in range(126, 132):
			img.set_pixel(x, y, Color(0.2, 0.17, 0.14))
	for y in range(60, 100):
		for x in range(132, 132 + int((100 - y) * 1.4)):
			img.set_pixel(x, y, Color(0.86, 0.3, 0.22))
	DirAccess.make_dir_recursive_absolute("res://assets/icon")
	img.save_png("res://assets/icon/icon_256.png")
	img.resize(192, 192, Image.INTERPOLATE_LANCZOS)
	img.save_png("res://assets/icon/icon_192.png")
	print("icons written")
	quit()
