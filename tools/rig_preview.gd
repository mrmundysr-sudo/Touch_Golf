extends SceneTree
## Renders the humanoid2d rig for two characters at the key frames of the same motion data (needs a display):
##   godot --path . -s tools/rig_preview.gd -- --out=captures/rig --motion=res://assets/motion/full_swing.json
## Top row: Matthew, bottom row: Riley - identical animation data, different character assets.

var args := {}

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--") and a.contains("="):
			var kv := a.substr(2).split("=", true, 1)
			args[kv[0]] = kv[1]
	_run.call_deferred()

func _run() -> void:
	var out: String = args.get("out", "user://rig")
	DirAccess.make_dir_recursive_absolute(out)
	var motion := TGMotion2D.load_file(args.get("motion", "res://assets/motion/full_swing.json"))
	RenderingServer.set_default_clear_color(Color(0.93, 0.90, 0.82))
	var keys: Array = [8, 40, 56, 72, 88, 100, 116, 124, 130, 136, 152, 176]
	if args.has("keys"):
		keys = Array(str(args.keys).split(",")).map(func(x): return int(x))
	var ids := ["matthew", "riley"]
	var solver := TGPoseSolver2D.new()
	var chars := []
	var vs := Vector2(root.size)
	var cell := Vector2(vs.x / keys.size(), vs.y / ids.size())
	var gaps := []
	for r in ids.size():
		for k in keys.size():
			var c := TGCharacter2D.new()
			root.add_child(c)
			c.load_character("res://assets/characters2d/%s/character.json" % ids[r])
			var s := cell.y * float(args.get("fill", "0.80")) / (c.J("sole_l").y - c.J("head_top").y)
			c.scale = Vector2(s, s)
			c.position = Vector2(cell.x * (k + 0.5), cell.y * r + cell.y * 0.92 - c.J("sole_l").y * s)
			solver.apply(c, motion.sample(keys[k]))
			gaps.append(solver.stats.hand_gap_px)
			chars.append(c)
	for i in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(out + "/rig_keys.png")
	print("RIG max hand gap px: %.2f  frames %s" % [gaps.max(), keys])
	quit()
