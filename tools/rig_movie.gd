extends SceneTree
## Side-by-side swing of two characters from ONE motion file (record with --write-movie):
##   godot --path . --resolution 1280x720 --write-movie out.avi --fixed-fps 30 -s tools/rig_movie.gd

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	RenderingServer.set_default_clear_color(Color(0.93, 0.90, 0.82))
	var motion := TGMotion2D.load_file("res://assets/motion/full_swing.json")
	var solver := TGPoseSolver2D.new()
	var chars := []
	var vs := Vector2(root.size)
	var labels := ["Matthew", "Riley"]
	for i in 2:
		var c := TGCharacter2D.new()
		root.add_child(c)
		c.load_character("res://assets/characters2d/%s/character.json" % ["matthew", "riley"][i])
		var s := vs.y * 0.52 / (c.J("sole_l").y - c.J("head_top").y)
		c.scale = Vector2(s, s)
		c.position = Vector2(vs.x * (0.28 + 0.44 * i), vs.y * 0.86 - c.J("sole_l").y * s)
		chars.append(c)
		var l := Label.new()
		l.text = labels[i] + "  (same motion data)"
		l.add_theme_font_size_override("font_size", 26)
		l.add_theme_color_override("font_color", Color(0.2, 0.17, 0.14))
		l.position = Vector2(vs.x * (0.28 + 0.44 * i) - 140, vs.y * 0.90)
		root.add_child(l)
	var a0 := motion.marker("address")
	var fin := motion.marker("finish")
	# address hold, then the swing at game speed (backswing 1.6x, downswing 3.4x, follow-through 2.2x)
	var f := a0
	var t := 0.0
	while f < fin:
		var dt := 1.0 / 30.0
		t += dt
		if t > 0.6:
			var sp := 1.6 if f < motion.marker("top") else (3.4 if f < motion.marker("impact") else 2.2)
			f += motion.fps * sp * dt
		for c in chars:
			solver.apply(c, motion.sample(minf(f, fin)))
		await process_frame
	for i in 30:
		await process_frame
	quit()
