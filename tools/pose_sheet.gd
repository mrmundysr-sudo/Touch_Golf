extends SceneTree
## Renders the placeholder golfer in each key pose from two angles (needs a display):
##   godot --path . -s tools/pose_sheet.gd -- --out=captures/poses

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var out := "captures/poses"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	var world := Node3D.new()
	root.add_child(world)
	TGEnvironment.create(world, true, true)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(20, 20)
	ground.mesh = pm
	ground.material_override = TGCourseView.toon(Color(0.55, 0.70, 0.38), false)
	world.add_child(ground)
	var g := TGGolfer.new()
	world.add_child(g)
	g.build()
	g.player.stop()
	var ball := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.03
	sm.height = 0.06
	ball.mesh = sm
	ball.material_override = TGCourseView.toon(Color.WHITE)
	world.add_child(ball)
	g.place_at(Vector3.ZERO, Vector3(0, 0, -1), 0.0)
	ball.position = Vector3(0, 0.03, 0)
	var cam := Camera3D.new()
	cam.fov = 40
	world.add_child(cam)
	cam.current = true
	var poses := {"address": TGGolfer.POSE_ADDRESS, "top": TGGolfer.POSE_TOP, "impact": TGGolfer.POSE_IMPACT, "finish": TGGolfer.POSE_FINISH,
		"cheer": TGGolfer.POSE_CHEER, "slump": TGGolfer.POSE_SLUMP}
	var views := {"dtl": Vector3(0, 1.1, 4.2), "face": Vector3(3.2, 1.0, 0.0)}
	for pn in poses:
		g._apply_pose(poses[pn])
		for vn in views:
			cam.global_position = views[vn]
			cam.look_at(Vector3(-0.7, 0.8, 0), Vector3.UP)
			for i in 4:
				await process_frame
			await RenderingServer.frame_post_draw
			var img := root.get_viewport().get_texture().get_image()
			img.resize(img.get_width() / 2, img.get_height() / 2)
			img.save_png("%s/%s_%s.png" % [out, pn, vn])
	print("poses saved")
	quit()
