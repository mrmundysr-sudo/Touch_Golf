extends SceneTree
## The 2D skeletal character system: two different character assets play the SAME motion file; check the
## constraints that make it look right, over every frame of the swing.
##   godot --headless --path . -s tests/test_rig2d.gd

var failed := 0
var passed := 0

func check(c: bool, name: String, detail := "") -> void:
	if c:
		passed += 1
		print("PASS ", name, "  ", detail)
	else:
		failed += 1
		print("FAIL ", name, "  ", detail)

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var motion := TGMotion2D.load_file("res://assets/motion/full_swing.json")
	check(motion != null and motion.frames > 100, "motion data loads", "%d frames" % motion.frames)
	var solver := TGPoseSolver2D.new()
	var tips := {}
	for id in ["matthew", "riley"]:
		var c := TGCharacter2D.new()
		root.add_child(c)
		check(c.load_character("res://assets/characters2d/%s/character.json" % id), "%s character asset loads" % id)
		var leg := c.leg_length()
		var gap := 0.0
		var lead_slide := 0.0
		var a0 := motion.marker("address")
		solver.apply(c, motion.sample(a0))
		var ank0: Vector2 = solver.stats.ankle_l
		var tip0: Vector2 = solver.stats.club_tip
		for f in range(int(a0), int(motion.marker("finish")) + 1):
			solver.apply(c, motion.sample(f))
			gap = maxf(gap, solver.stats.hand_gap_px)
			if f <= motion.marker("impact") + 6:
				lead_slide = maxf(lead_slide, (solver.stats.ankle_l as Vector2).distance_to(ank0))
		solver.apply(c, motion.sample(motion.marker("impact")))
		var tip_imp: Vector2 = solver.stats.club_tip
		tips[id] = [tip0 / leg, tip_imp / leg]
		check(gap < 1.0, "%s: trail hand stays on the club grip in every frame" % id, "max gap %.2f px" % gap)
		check(lead_slide / leg < 0.04, "%s: lead foot planted from address through impact" % id, "max slide %.1f%% of leg length" % (lead_slide / leg * 100.0))
		check(tip_imp.distance_to(tip0) / leg < 0.35, "%s: club head returns to the ball at the impact frame" % id,
			"%.0f%% of leg length from the address position" % (tip_imp.distance_to(tip0) / leg * 100.0))
	var same_shape: bool = (tips.matthew[1] as Vector2).distance_to(tips.riley[1]) < 0.25
	check(same_shape, "both characters reach the same (normalised) impact position from one motion file")
	print("TOTAL: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)
