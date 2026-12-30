extends Node3D
## Fast-forward life test. -- <seed> <sim_seconds>. Prints FAIL lines and exits 1 on any fault.
func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var h := House.new()
	add_child(h)
	await h.nav_ready
	var cut := 0
	for x in h.slots:
		if h.find_path(h.slots[0].approach, x.approach).is_empty(): cut += 1; print("FAIL unreachable %s/%s" % [x.room, x.kind])
	print("NAV slots=%d unreachable=%d" % [h.slots.size(), cut])
	var s := Simulation.new()
	s.seed_value = int(args[0])
	add_child(s)
	var fx := SimFixture.new(); fx.rng.seed = s.seed_value; s.provider = fx; s.begin(h)
	s.running = false
	var states := {}
	var rooms := {}
	var bad := {}
	if cut: bad["unreachable spots"] = 1
	var ev := {}
	s.bus.event.connect(func(e): ev[e.type] = ev.get(e.type, 0) + 1; if not e.simulated: bad["unflagged event"] = 1)
	var total := float(args[1])
	var t := 0.0
	var next := 240.0
	var kinds: Array = SimFixture.PLANS.keys()
	var dt := 0.1
	var slow := 0.0
	var t0 := Time.get_ticks_msec()
	while t < total:
		if t >= next: s.provider.start("", kinds[int(next / 600.0) % kinds.size()]); next += 600.0
		for m in s.provider.missions.values():
			if m.phase == "approval":
				m["held"] = m.get("held", 0.0) + dt
				if m.held > 12.0: s.provider.approve(m.id, true)
		s.step(dt)
		t += dt; slow += dt
		if slow >= 1.0:
			slow = 0.0
			var used := {}
			for a in s.agents:
				states[a.state] = states.get(a.state, 0) + 1
				if a.seated and a.blend >= 1.0 and a.activation <= 0.0 and a.anim.action.begins_with("sit") and a.place.seat < 0.2: bad["%s sits on nothing at %s/%s" % [a.slot_name, a.place.room, a.place.kind]] = 1
				if a.seated:
					if used.has(a.place.id): bad["double booked %s/%s by %s and %s" % [a.place.room, a.place.kind, used[a.place.id], a.slot_name]] = 1
					used[a.place.id] = a.slot_name
					rooms[a.place.room] = rooms.get(a.place.room, 0) + 1
				if not is_finite(a.global_position.x) or not Rect2(Vector2.ZERO, h.size).has_point(House.to_px(a.global_position)): bad["out of world " + a.slot_name + str(a.global_position)] = 1
	for f in s.faults: bad[f] = 1
	for m in s.provider.missions.values(): if m.phase != "done" and bus_age(s, m) > 540.0: bad["mission %s unfinished: %s" % [m.id, m.phase]] = 1
	for r in h.rooms: if r != "stairs" and not rooms.has(r): bad["room never used: " + r] = 1
	for w in ["Walking", "Working", "Researching", "Eating", "Drinking", "Cooking", "Sleeping", "Reading", "Gaming", "Bathroom", "Relaxing", "Acknowledging", "Waiting for a colleague", "Overseeing", "Preparing", "Recovering", "Waiting for approval", "Completing", "Activating ability"]:
		if not states.has(w): bad["state never reached: " + w] = 1
	for a in s.agents:
		var c: Dictionary = s.stats[a.slot_name]
		var sum := 0
		for v in c.values(): sum += v
		var most := 0.0
		for v in c.values(): most = maxf(most, float(v) / maxf(sum, 1))
		if sum > 12 and (most > 0.4 or c.size() < 6): bad["repetitive: %s %s" % [a.slot_name, c]] = 1
		print("AGENT %-12s activities=%d kinds=%d most_common=%.0f%%" % [a.slot_name, sum, c.size(), most * 100])
	print("SOAK seed=%s sim_s=%d wall_ms=%d missions=%d done=%d events=%s" % [args[0], int(t), Time.get_ticks_msec() - t0, s.provider.missions.size(), s.provider.missions.values().filter(func(m): return m.phase == "done").size(), ev])
	print("STATES ", states)
	for b in bad: print("FAIL ", b)
	print("RESULT ", "PASS" if bad.is_empty() else "FAIL")
	get_tree().quit(0 if bad.is_empty() else 1)

func bus_age(s: Simulation, m: Dictionary) -> float: return s.bus.clock - m.started
