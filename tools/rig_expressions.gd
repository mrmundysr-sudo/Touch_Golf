extends SceneTree
## Expression sheet: one character at address with each expression head (needs a display).
##   godot --path . -s tools/rig_expressions.gd -- --out=captures/x [--char=matthew] [--frame=8]

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--") and a.contains("="):
			var kv := a.substr(2).split("=", true, 1)
			args[kv[0]] = kv[1]
	var out: String = args.get("out", "user://x")
	DirAccess.make_dir_recursive_absolute(out)
	var motion := TGMotion2D.load_file("res://assets/motion/full_swing.json")
	var names := ["neutral", "focused", "happy", "cheering", "disappointed", "surprised"]
	var vp := SubViewport.new()
	vp.size = Vector2i(1800, 560)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	RenderingServer.set_default_clear_color(Color(0.93, 0.90, 0.82))
	var solver := TGPoseSolver2D.new()
	for i in names.size():
		var c := TGCharacter2D.new()
		vp.add_child(c)
		c.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		c.load_character("res://assets/characters2d/%s/character.json" % args.get("char", "matthew"))
		solver.apply(c, motion.sample(float(args.get("frame", "8"))))
		c.set_expression(names[i])
		var s := 1.5 * 560.0 / (c.J("sole_l").y - c.J("head_top").y)
		c.scale = Vector2(s, s)
		# upper body close-up: the head near the top
		c.position = Vector2(300.0 * i + 150.0, 80.0 - c.J("head_top").y * s)
	for i in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	vp.get_texture().get_image().save_png(out + "/expressions.png")
	quit()
