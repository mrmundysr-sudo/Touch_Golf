extends SceneTree
## Rendering benchmark of the real game scene from fixed viewpoints (needs a display):
##   godot --path . --resolution 1280x720 -s tools/bench.gd -- --out=captures/bench --secs=6
## For each view x setting (full / no paper pass / no shadows / neither) it measures frames per second and records
## draw calls, primitives and memory. Prints one CSV line per case and saves bench.csv.

var args := {}

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--") and a.contains("="):
			var kv := a.substr(2).split("=", true, 1)
			args[kv[0]] = kv[1]
	_run.call_deferred()

func _measure(secs: float) -> Dictionary:
	for i in 10:
		await process_frame
	var f0 := Engine.get_frames_drawn()
	var t0 := Time.get_ticks_usec()
	var dc := 0.0
	var pr := 0.0
	var n := 0
	while Time.get_ticks_usec() - t0 < secs * 1e6:
		await process_frame
		dc += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		pr += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
		n += 1
	var el := (Time.get_ticks_usec() - t0) / 1e6
	var frames := Engine.get_frames_drawn() - f0
	return {"fps": frames / el, "ms": el * 1000.0 / maxf(frames, 1), "draw": dc / maxf(n, 1), "tris": pr / maxf(n, 1)}

func _run() -> void:
	var out: String = args.get("out", "user://bench")
	DirAccess.make_dir_recursive_absolute(out)
	var secs := float(args.get("secs", "6"))
	var game: TGGolfGame = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	while game.phase != TGGolfGame.Phase.AIM:
		await process_frame
	game.hud.visible = args.get("hud", "1") == "1"
	# --hide=Terrain,Trees_0,... hides course layers to attribute cost; --only=view,setting limits the matrix
	for n in str(args.get("hide", "")).split(",", false):
		for c2 in game.view.get_children():
			if c2.name.begins_with(n):
				c2.visible = false
	if args.get("golfer", "1") == "0":
		game.golfer.visible = false
	var post := game.get_node_or_null("PaperPost") as CanvasLayer
	var sun := game.get_node("Sun") as DirectionalLight3D
	var cam := game.cam
	cam.set_process(false)
	var c := game.course
	var tee := game.ball_pos
	var pin := c.cup
	var mid2 := game.data.spine[int(game.data.spine.size() * 0.55)]
	var mid := Vector3(mid2.x, c.height(mid2.x, mid2.y), mid2.y)
	var views := {
		"tee_address": [tee - (mid - tee).normalized() * 5.2 + Vector3(0, 1.9, 0), mid + Vector3(0, 3, 0)],
		"ball_flight": [mid + Vector3(0, 30, 0) - (pin - mid).normalized() * 40.0, mid],
		"green_putt": [pin + (mid - pin).normalized() * 6.0 + Vector3(0, 1.3, 0), pin],
		"overhead": [(tee + pin) * 0.5 + Vector3(0, 260, 40), (tee + pin) * 0.5],
	}
	var settings := {"full": [true, true], "no_post": [false, true], "no_shadows": [true, false], "minimal": [false, false]}
	var lines := ["resolution,view,setting,fps,frame_ms,draw_calls,primitives,video_mem_mb,static_mem_mb"]
	var res := "%dx%d" % [root.size.x, root.size.y]
	var only: String = args.get("only", "")
	for vn in views:
		if only != "" and not only.begins_with(vn):
			continue
		cam.global_position = views[vn][0]
		cam.look_at(views[vn][1], Vector3.UP)
		for sn in settings:
			if only.contains(",") and not only.ends_with(sn):
				continue
			if post:
				post.visible = settings[sn][0]
			sun.shadow_enabled = settings[sn][1]
			var m := await _measure(secs)
			var line := "%s,%s,%s,%.1f,%.1f,%.0f,%.0f,%.1f,%.1f" % [res, vn, sn, m.fps, m.ms, m.draw, m.tris,
				Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0, Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0]
			lines.append(line)
			print("BENCH ", line)
		if post:
			post.visible = true
		sun.shadow_enabled = true
		await process_frame
		await RenderingServer.frame_post_draw
		root.get_viewport().get_texture().get_image().save_png("%s/%s_%s.png" % [out, res, vn])
	FileAccess.open("%s/bench_%s.csv" % [out, res], FileAccess.WRITE).store_string("\n".join(lines))
	quit()
