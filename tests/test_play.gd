extends SceneTree
## Plays the hole in the real game window with real touch gestures (needs a display; under CI use xvfb-run):
##   godot --path . -s tests/test_play.gd -- --out=captures/play [--seed=4242] [--shots=1]
## Each swing is a finger press, pull-down (power) and upward flick pushed through Input.parse_input_event, the same
## path a phone's touchscreen uses. The "player" reads the distance like a human would (the game's pin marker on
## the meter) and adds a little human error. Logs perf.csv (fps, frame time, draw calls, primitives, memory).

var out := "user://play"
var args := {}
var failed := 0
var passed := 0
var _perf: FileAccess
var _t0 := 0
var game: TGGolfGame
var rng := RandomNumberGenerator.new()

func check(c: bool, name: String, detail := "") -> void:
	if c:
		passed += 1
		print("PASS ", name, "  ", detail)
	else:
		failed += 1
		print("FAIL ", name, "  ", detail)

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--") and a.contains("="):
			var kv := a.substr(2).split("=", true, 1)
			args[kv[0]] = kv[1]
	out = args.get("out", out)
	DirAccess.make_dir_recursive_absolute(out)
	if args.has("seed"):
		OS.set_environment("TG_SEED", args.seed)
	rng.seed = int(args.get("bot_seed", "5"))
	_t0 = Time.get_ticks_msec()
	_perf = FileAccess.open(out + "/perf.csv", FileAccess.WRITE)
	_perf.store_line("t_s,phase,fps,frame_ms,draw_calls,primitives,objects,video_mem_mb,static_mem_mb,nodes")
	create_timer(float(args.get("watchdog", "900")), true, false, true).timeout.connect(func():
		print("FAIL watchdog")
		_end())
	_perf_loop()
	_run.call_deferred()

func now() -> float:
	return (Time.get_ticks_msec() - _t0) / 1000.0

func _perf_loop() -> void:
	while true:
		await create_timer(1.0, true, false, true).timeout
		_perf.store_line("%.1f,%s,%d,%.2f,%d,%d,%d,%.1f,%.1f,%d" % [now(), str(game.phase) if game else "-",
			Performance.get_monitor(Performance.TIME_FPS), Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
			Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
			Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME), Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0,
			Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0, Performance.get_monitor(Performance.OBJECT_NODE_COUNT)])
		_perf.flush()

var _shot_n := 0
func snap(name: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image()
	_shot_n += 1
	img.save_png("%s/%02d_%s.png" % [out, _shot_n, name])

func wait(s: float) -> void:
	await create_timer(s, true, false, true).timeout

func touch(pos: Vector2, pressed: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = 0
	e.position = pos
	e.pressed = pressed
	Input.parse_input_event(e)
	await process_frame

func drag(pos: Vector2, rel: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = 0
	e.position = pos
	e.relative = rel
	Input.parse_input_event(e)
	await process_frame

## A real swing gesture in window pixels: press, pull down to `power`, flick up at an angle for `accuracy`.
func swing_gesture(power: float, accuracy: float, mid_shot := "") -> void:
	var win := Vector2(root.size)
	var vp := root.get_visible_rect().size
	var k := win.y / vp.y                       # canvas -> window pixels
	var pull := game.swing.pull_px() * k
	var start := Vector2(win.x * 0.5, win.y * 0.42)
	await touch(start, true)
	var p := start
	var steps := 12
	for i in steps:
		var np := start + Vector2(0, pull * power * (i + 1) / steps)
		await drag(np, np - p)
		p = np
		await wait(0.03)
	if mid_shot != "":
		await snap(mid_shot)
	# flick up through the start line; horizontal drift sets accuracy (28 deg = full error)
	var ang := deg_to_rad(accuracy * 28.0)
	var up_len := p.y - start.y + 40.0 * k
	for i in 5:
		var np2 := p + Vector2(sin(ang), -cos(ang)) * up_len * (i + 1) / 5.0
		await drag(np2, np2 - p)
	await touch(p + Vector2(sin(ang), -cos(ang)) * up_len, false)

func _run() -> void:
	var t := now()
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	while game.phase != TGGolfGame.Phase.AIM and now() - t < 60:
		await process_frame
	print("LOAD: %.2f s to first shot (%s)" % [now() - t, game.load_ms])
	check(game.phase == TGGolfGame.Phase.AIM, "hole loads and waits for the first shot")
	await wait(2.5)
	await snap("tee_address")
	var max_shots := int(args.get("shots", "14"))
	var log := []
	while game.phase != TGGolfGame.Phase.HOLED and log.size() < max_shots:
		while game.phase != TGGolfGame.Phase.AIM and game.phase != TGGolfGame.Phase.HOLED:
			await process_frame
		if game.phase == TGGolfGame.Phase.HOLED:
			break
		await wait(1.2)
		var dist := game._target_distance()
		var reach := game.clubs.full_carry(game.club)
		var putting := TGClubs.is_putter(game.club)
		var want := game.clubs.power_for(game.club, dist) if dist < reach * 1.02 else 1.0
		if putting:
			want *= 1.08          # firm enough to reach the hole
		want = clampf(want * rng.randf_range(0.95, 1.04), 0.05, 1.05)
		var acc := rng.randf_range(-0.12, 0.12)
		var before := game.strokes
		var n := log.size() + 1
		await swing_gesture(want, acc, "backswing_%02d" % n if n <= 2 else "")
		var t_shot := now()
		while game.phase == TGGolfGame.Phase.AIM and now() - t_shot < 3.0:
			await process_frame
		if n <= 5:
			await wait(0.3)
			await snap("swing_%02d" % n)
		if game.phase == TGGolfGame.Phase.AIM:
			print("gesture did not trigger a swing")
			check(false, "swing gesture %d recognised" % n)
			break
		await wait(1.5)
		if n <= 3 or putting:
			await snap("flight_%02d" % n)
		while game.phase == TGGolfGame.Phase.SWING or game.phase == TGGolfGame.Phase.FLIGHT:
			await process_frame
		var entry: Dictionary = game.shot_log[game.shot_log.size() - 1].duplicate()
		entry["dist_before_yd"] = snappedf(dist * 1.0936, 0.1)
		entry["strokes_after"] = game.strokes
		log.append(entry)
		print("SHOT %d: %s" % [n, JSON.stringify(entry)])
		check(game.strokes >= before + 1, "shot %d counted" % n)
		await wait(0.4)
		await snap("rest_%02d" % n)
	await wait(3.5)
	await snap("finish")
	check(game.phase == TGGolfGame.Phase.HOLED, "hole completed (ball in the cup)", "strokes %d par %d" % [game.strokes, game.data.par])
	check(game.hud.scorecard.visible, "scorecard shown")
	FileAccess.open(out + "/shots.json", FileAccess.WRITE).store_string(JSON.stringify(log, "  "))
	_end()

func _end() -> void:
	print("TOTAL: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)
