extends SceneTree
## In-game visual check of the skeletal golfer (needs a display): loads the real game, enters the face-on swing view
## and captures the golfer at the swing's key frames, a putting stance and a reaction expression.
##   TG_GOLFER=<id or res://.../character.json> godot --path . --resolution 1280x720 -s tools/rig_game_capture.gd -- --out=captures/game [--demo]
## Recording: add `--fixed-fps 30` before -s and `--seq=<dir>` after --: every demo frame is saved from the game's own
## viewport (any orientation; Godot's --write-movie keeps the project's landscape window size).
## Frames: address, backswing, top, downswing, impact, follow-through, finish, chip, putting stance (TGRigGolfer API).

var out := "user://game_capture"
var demo := false      # --demo: after the stills, play a drive, a chip and a putt at game speed
var seq := ""          # --seq=<dir>: save every frame of the demo there (PNG sequence)
var _recording := false
var _seq_n := 0

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		if a == "--demo":
			demo = true
		if a.begins_with("--seq="):
			seq = a.substr(6)
			DirAccess.make_dir_recursive_absolute(seq)
	DirAccess.make_dir_recursive_absolute(out)
	_run.call_deferred()
	if seq != "":
		_record_loop()

func _record_loop() -> void:
	while true:
		await RenderingServer.frame_post_draw
		if _recording:
			root.get_viewport().get_texture().get_image().save_jpg("%s/%05d.jpg" % [seq, _seq_n], 0.9)
			_seq_n += 1

func snap(name: String) -> void:
	for i in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, name])
	print("CAPTURE ", name)

func hold(g: TGRigGolfer, f: float) -> void:
	g._playing = false
	g.frame = f
	g._target = f

func _run() -> void:
	var game: TGGolfGame = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	var t := Time.get_ticks_msec()
	while game.phase != TGGolfGame.Phase.AIM and Time.get_ticks_msec() - t < 60000:
		await process_frame
	var g := game.golfer as TGRigGolfer
	if g == null:
		print("not a skeletal golfer")
		quit(1)
		return
	await create_timer(1.5).timeout
	game._enter_swing_view()
	await create_timer(1.2).timeout
	var m := g.motion
	var keys := {"1_address": m.marker("address"), "2_backswing": m.marker("takeaway") + 22, "3_top": m.marker("top"),
		"4_downswing": m.marker("top") + 16, "5_impact": m.marker("impact"), "6_follow": m.marker("impact") + 14,
		"7_finish": m.marker("finish")}
	g.character.set_expression("focused")
	for k in keys:
		hold(g, keys[k])
		if k == "7_finish":
			g.react("great")
		await snap(k)
	g.address("chip")
	g.backswing(1.0)
	await create_timer(0.6).timeout
	await snap("8a_chip_backswing")
	g.react("thinking")
	g.address("putter")
	g.backswing(1.0)
	await create_timer(0.6).timeout
	await snap("8_putting_backstroke")
	print("VIEWS at finish: ", g.solver.stats.get("views", {}))
	if demo:
		# real-time demo: a full drive, a chip and a putt, each with the game's reaction
		_recording = seq != ""
		for stroke in [["wood", 1.0, "great"], ["chip", 0.8, "good"], ["putter", 0.9, "holed"]]:
			g.address(stroke[0])
			g.react("thinking")
			await create_timer(0.9).timeout
			for i in 30:                       # the player's pull, as the game feeds it
				g.backswing((i + 1) / 30.0 * stroke[1])
				await process_frame
			await create_timer(0.5).timeout
			g.swing()
			await create_timer(1.5).timeout
			g.react(stroke[2])
			await create_timer(1.3).timeout
		_recording = false
		await snap("9_reaction_holed")
	quit()
