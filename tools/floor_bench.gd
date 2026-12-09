extends SceneTree
## Baseline: frames per second of an (almost) empty Godot 3D scene on this machine (plain sky + one cube).
func _initialize() -> void:
	_run.call_deferred()
func _run() -> void:
	var w := Node3D.new()
	root.add_child(w)
	var mode := "plain"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--mode="):
			mode = a.substr(7)
	if mode == "env":
		TGEnvironment.create(w, false, false)
	var cam := Camera3D.new()
	w.add_child(cam)
	cam.current = true
	var mi := MeshInstance3D.new()
	mi.mesh = BoxMesh.new()
	mi.position = Vector3(0, 0, -4)
	w.add_child(mi)
	for i in 20:
		await process_frame
	var f0 := Engine.get_frames_drawn()
	var t0 := Time.get_ticks_usec()
	while Time.get_ticks_usec() - t0 < 5e6:
		await process_frame
	var el := (Time.get_ticks_usec() - t0) / 1e6
	print("FLOOR %s %dx%d fps=%.1f" % [mode, root.size.x, root.size.y, (Engine.get_frames_drawn() - f0) / el])
	quit()
