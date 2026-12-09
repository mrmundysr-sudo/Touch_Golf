extends SceneTree
## Club distances from the physics (flat fairway, still air) and shot shaping sanity.
func _init() -> void:
	var c := TGClubs.new()
	var t := Time.get_ticks_msec()
	var prev := 1e9
	var ok := true
	for i in TGClubs.SET.size():
		var full := c.full_carry(i)
		print("%-9s full carry %6.1f m (%5.1f yd)   50%%: %5.1f m   power for 100 m: %.2f" % [TGClubs.club_name(i), full, full * 1.0936, c.carry_at(i, 0.5), c.power_for(i, 100.0)])
		if i < TGClubs.PUTTER and full >= prev:
			ok = false
		prev = full
	print("tables built in %d ms" % (Time.get_ticks_msec() - t))
	print("auto club: 150 m fairway -> %s, 240 m tee -> %s, 8 m green -> %s, 30 m bunker -> %s" % [TGClubs.club_name(c.auto_club(150, 0, false)),
		TGClubs.club_name(c.auto_club(240, 4, true)), TGClubs.club_name(c.auto_club(8, 2, false)), TGClubs.club_name(c.auto_club(30, 5, false))])
	print("PASS" if ok else "FAIL", " clubs get shorter down the set")
	print("TOTAL: %d passed, %d failed" % [1 if ok else 0, 0 if ok else 1])
	quit(0 if ok else 1)
