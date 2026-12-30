extends Node3D
## Do the characters follow the real work? The work is set by hand here, exactly as missions, the cloud and direct orders describe it. No AI runs.
class Still extends LiveProvider:
	func step(_dt: float, _r: Callable) -> void: pass
var bad := 0
var n := 0
var s := Simulation.new()
var trail := {}
func ok(c: bool, w: String) -> void:
	n += 1
	if not c: bad += 1; print("FAIL ", w)
func run(t: float) -> void:
	for i in int(t / 0.1):
		s.step(0.1)
		for a in s.agents:
			var l: Array = trail.get_or_add(a.slot_name, [])
			if l.is_empty() or l[-1] != a.state: l.append(a.state)
			if not a.duty.is_empty() and a.state in ["Sleeping", "Gaming", "Eating", "Drinking", "Cooking", "Relaxing", "Bathroom", "Talking", "Reading", "Walking"]: ok(false, "%s is %s while the work says %s" % [a.slot_name, a.state, a.duty.do])
			if not a.duty.is_empty() and a.seated and (a.place.kind != "work" or a.owner_of(a.place) != a.slot_name): ok(false, "%s works at %s" % [a.slot_name, a.place.kind])
func order(who: String, want: Array) -> void:
	var l: Array = trail.get(who, []); var i := 0
	for x in l: if i < want.size() and x == want[i]: i += 1
	ok(i == want.size(), "%s: %s, wanted %s" % [who, l, want])
func task(a: String, st: String, needs := [], note := "") -> Dictionary: return {"agent": a, "name": "Step of " + a, "needs": needs, "state": st, "note": note, "left": 1.0, "total": 1.0}
func _ready() -> void:
	var h := House.new(); add_child(h); await h.nav_ready; add_child(s); var p := Still.new(); var b := Brain.new(); p.brain = b; s.provider = p; s.begin(h); s.running = false; run(60.0)
	# everybody is put into a different kind of leisure, one is asleep
	var bed: Dictionary = s.bed_of("engineering"); var e: Agent = s.by_slot.engineering; e.needs.energy = 0.1; e.go(bed, e._arrive(bed, 500.0)); run(45.0); ok(e.state == "Sleeping", "not asleep: " + e.state); trail = {}
	var m := {"id": "T1", "goal": "x", "phase": "planning", "team": ["command"], "tasks": []}; p.missions.T1 = m; run(2.0); ok(s.by_slot.command.duty.get("do", "") == "work" and s.by_slot.command.mode == "mission", "planning"); ok(s.by_slot.knowledge.duty.is_empty(), "an agent without work was called")
	m.team = ["command", "engineering", "knowledge", "oversight"]; m.tasks = [task("knowledge", "active"), task("engineering", "active"), task("oversight", "waiting", [0, 1])]; m.phase = "running"; run(75.0)
	order("engineering", ["Sleeping", "Waking up", "Acknowledging", "Preparing", "Activating ability", "Working"]); order("knowledge", ["Acknowledging", "Preparing", "Activating ability", "Working"]); ok(s.by_slot.oversight.state == "Waiting for a colleague" and "Waiting for" in s.by_slot.oversight.label, "oversight: " + s.by_slot.oversight.state); ok(s.by_slot.command.state == "Overseeing", "command: " + s.by_slot.command.state)
	ok(s.by_slot.engineering.at_work() and s.by_slot.knowledge.at_work(), "not at their own desks"); m.tasks[1].note = "queued, free again in 40 s"; run(1.0); ok(e.state == "Waiting for resources" and "queued" in e.label.to_lower(), "queue: " + e.state); m.tasks[1].note = ""; run(1.0); ok(e.state == "Working", "back to work: " + e.state)
	m.tasks[0].state = "recovering"; run(60.0); order("recovery", ["Acknowledging", "Preparing", "Recovering"]); ok(s.by_slot.knowledge.state == "Waiting for a colleague", "helped agent"); m.tasks[0].state = "active"; run(4.0); ok(s.by_slot.recovery.duty.is_empty() and s.by_slot.recovery.mode == "free", "recovery not released")
	trail = {}; m.tasks[0].state = "done"; s.bus.send("AgentTaskCompleted", "T1", "knowledge", {"task": "x"}); run(1.0); ok(s.by_slot.knowledge.state == "Completing", "no completion: " + s.by_slot.knowledge.state); run(20.0); ok(s.by_slot.knowledge.duty.is_empty() and s.by_slot.knowledge.state != "Completing", "no leisure after the work"); order("knowledge", ["Completing", "Walking"])
	m.tasks[1].state = "done"; s.bus.send("AgentTaskCompleted", "T1", "engineering", {"task": "x"}); m.tasks[2].state = "active"; run(1.0); ok(s.by_slot.oversight.state == "Working", "review"); m.tasks[2].state = "done"; m.phase = "approval"; run(1.0); ok(s.by_slot.oversight.state == "Waiting for approval", "approval"); m.phase = "done"; s.bus.send("MissionCompleted", "T1", "command", {"team": m.team, "seconds": 1}); run(1.0); ok(s.by_slot.oversight.state == "Completing", "end"); run(15.0); ok(s.agents.all(func(a): return a.mode == "free"), "somebody is kept after the end")
	# two missions at once: the end of one does not free the worker of the other; a failure looks like one
	p.missions = {"A": {"id": "A", "goal": "a", "phase": "running", "team": ["command", "research"], "tasks": [task("research", "active")]}, "B": {"id": "B", "goal": "b", "phase": "running", "team": ["command", "creative", "research"], "tasks": [task("creative", "active")]}}; run(60.0); p.missions.B.phase = "done"; s.bus.send("MissionCompleted", "B", "command", {"team": ["command", "creative", "research"], "seconds": 1}); run(3.0); ok(s.by_slot.research.state == "Researching", "the other mission lost its worker"); ok(s.by_slot.creative.mode == "free", "creative kept")
	p.missions.A.phase = "paused"; s.bus.send("MissionFailed", "A", "command", {"team": ["command", "research"], "why": "No service"}); run(1.0); ok(s.by_slot.research.state == "Setback", "failure: " + s.by_slot.research.state); run(12.0)
	# a direct order, a question, the cloud with this app only watching, and a lost connection
	trail = {}; b._now("desktop", "Thinking"); run(60.0); order("desktop", ["Acknowledging", "Preparing", "Activating ability", "Working"]); b._asks[1] = {"slot": "desktop", "yes": null, "all": false}; run(1.0); ok(s.by_slot.desktop.state == "Waiting for approval", "question"); b._asks.clear(); b.went["desktop"] = false; b._now("desktop", ""); run(1.0); ok(s.by_slot.desktop.state == "Setback", "a failed order: " + s.by_slot.desktop.state)
	var c := Cloud.new(); c.cfg.on = true; c.keys["key"] = "x"; b.cloud = c; p.missions = {"C": {"id": "C", "goal": "c", "phase": "cloud", "team": ["command", "automation"], "tasks": [task("automation", "active")]}}; run(60.0); ok(s.by_slot.automation.state == "Working" and "in the cloud" in s.by_slot.automation.label, "cloud: " + s.by_slot.automation.label); c.trouble = "No internet connection."; run(1.0); ok(s.by_slot.automation.state == "Waiting for resources", "lost connection looks like work"); p.missions = {}; run(20.0)
	ok(s.agents.all(func(a): return a.mode == "free" and a.duty.is_empty()), "not free at the end"); ok(s.faults.is_empty(), str(s.faults)); print("DUTY checks=%d fails=%d result=%s" % [n, bad, "PASS" if bad == 0 else "FAIL"]); c.free(); b.free(); get_tree().quit(1 if bad else 0)
