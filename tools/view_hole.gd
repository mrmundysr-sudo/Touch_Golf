extends SceneTree
## Visual check of a generated hole (needs a display):
##   godot --path . -s tools/view_hole.gd -- --seed=4242 --out=captures/view
## Writes screenshots from the tee, mid-fairway, green and overhead; prints build stats.

var args := {}

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--") and a.contains("="):
			var kv := a.substr(2).split("=", true, 1)
			args[kv[0]] = kv[1]
	_run.call_deferred()

func _run() -> void:
	var out: String = args.get("out", "user://view")
	DirAccess.make_dir_recursive_absolute(out)
	var seed_val := int(args.get("seed", "4242"))
	var t := Time.get_ticks_msec()
	var data := TGHoleData.decode(TGHoleGenerator.generate(seed_val).encode())
	var course := TGCourse.new(data)
	var world := Node3D.new()
	root.add_child(world)
	TGEnvironment.create(world, args.get("post", "1") == "1")
	var view := TGCourseView.new()
	world.add_child(view)
	view.build(course)
	print("BUILD total %d ms  course %s  view %s" % [Time.get_ticks_msec() - t, course.build_ms, view.stats])
	var cam := Camera3D.new()
	cam.fov = 55
	cam.far = 1200
	world.add_child(cam)
	cam.current = true
	var tee := Vector3(data.tee.x, course.height(data.tee.x, data.tee.y), data.tee.y)
	var pin := course.cup
	var mid2 := data.spine[int(data.spine.size() * 0.55)]
	var mid := Vector3(mid2.x, course.height(mid2.x, mid2.y), mid2.y)
	var shots := [
		["tee", tee + (tee - mid).normalized() * 6.0 + Vector3(0, 2.2, 0), mid],
		["fairway", mid + (mid - pin).normalized() * 5.0 + Vector3(0, 2.0, 0), pin],
		["green", pin + (pin - mid).normalized() * 14.0 + Vector3(2, 2.5, 0), pin],
		["overhead", (tee + pin) * 0.5 + Vector3(60, 260, 30), (tee + pin) * 0.5],
	]
	for s in shots:
		cam.global_position = s[1]
		cam.look_at(s[2] + Vector3(0, 0.5, 0), Vector3.UP)
		for i in 8:
			await process_frame
		await RenderingServer.frame_post_draw
		var img := root.get_viewport().get_texture().get_image()
		img.save_png("%s/%s.png" % [out, s[0]])
		print("saved ", s[0])
	quit()
