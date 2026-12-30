class_name SimFixture
extends LiveProvider
## TEST ONLY, never exported: plays out made-up missions so the life test can exercise movement without any AI service.
const PLANS := {
	"website": ["Build a website", [["research", "Research requirements", [], 26], ["creative", "Visual direction", [0], 24], ["knowledge", "Write page copy", [0], 20], ["engineering", "Build the site", [1, 2], 40], ["automation", "Set up publishing workflow", [3], 18], ["oversight", "Verify output and safety", [3, 4], 16]]],
	"video": ["Produce a video package", [["research", "Find the angle", [], 22], ["creative", "Storyboard and thumbnail", [0], 34], ["knowledge", "Script and description", [0], 24], ["automation", "Render queue", [1], 20], ["oversight", "Fact and quality check", [2, 3], 14]]],
	"report": ["Write an intelligence report", [["research", "Gather and compare sources", [], 34], ["evolution", "Benchmark the claims", [0], 24], ["knowledge", "Assemble the report", [0, 1], 26], ["oversight", "Independent review", [2], 16]]],
	"desktop": ["Organise the desktop", [["desktop", "Survey open windows", [], 18], ["desktop", "Carry out approved steps", [0], 26], ["oversight", "Review the activity log", [1], 12]]],
}
var _n := 0
var rng := RandomNumberGenerator.new()

func start(goal: String, kind := "") -> String:
	if kind == "": kind = "website"
	_n += 1
	var id := "SIM-%03d" % _n
	var tasks := []
	for t in PLANS[kind][1]: tasks.append({"agent": t[0], "name": t[1], "needs": t[2], "left": float(t[3]), "total": float(t[3]), "state": "waiting"})
	var team := ["command"]
	for t in tasks: if t.agent not in team: team.append(t.agent)
	missions[id] = {"id": id, "goal": goal if goal != "" else PLANS[kind][0], "kind": kind, "tasks": tasks, "team": team, "phase": "briefing", "timer": 34.0, "progress": 0.0, "started": bus.clock,
		"hiccup": rng.randi_range(0, tasks.size() - 1), "hiccuped": false, "approval": tasks.size() - 1, "approved": false}
	bus.send("MissionAssigned", id, "command", {"goal": missions[id].goal, "team": team}, true)
	bus.send("AgentPlanning", id, "command", {"tasks": tasks.map(func(t): return t.name)}, true)
	return id

func approve(id: String, yes: bool) -> void:
	var m: Dictionary = missions.get(id, {})
	if m.is_empty() or m.phase != "approval": return
	bus.send("ApprovalResolved", id, "oversight", {"approved": yes}, true)
	if yes: m.approved = true; m.phase = "running"
	else: cancel(id)

func cancel(id: String) -> void:
	var m: Dictionary = missions.get(id, {})
	if m.is_empty() or m.phase in ["done", "cancelled"]: return
	m.phase = "cancelled"
	bus.send("MissionCancelled", id, "command", {"team": m.team}, true)

func step(dt: float, agent_ready: Callable) -> void:
	## Work starts when it can, wherever the character is.
	for m in missions.values():
		match m.phase:
			"briefing":
				m.timer -= dt
				if m.timer <= 0.0: m.phase = "running"
			"running":
				_play(m, dt, agent_ready)

func _play(m: Dictionary, dt: float, agent_ready: Callable) -> void:
	var done := 0
	var left := 0.0
	var total := 0.0
	var busy := {}
	for t in m.tasks: if t.state in ["travel", "active", "recovering"]: busy[t.agent] = true
	for i in m.tasks.size():
		var t: Dictionary = m.tasks[i]
		total += t.total; left += t.left
		match t.state:
			"waiting":
				if t.needs.all(func(k): return m.tasks[k].state == "done") and not busy.has(t.agent):
					if i == m.approval and not m.approved:
						m.phase = "approval"
						bus.send("WaitingForApproval", m.id, t.agent, {"what": "Allow “%s” to finish the mission?" % t.name}, true); return
					t.state = "travel"; busy[t.agent] = true
					bus.send(VERBS.get(t.agent, "AgentWorking"), m.id, t.agent, {"task": t.name}, true)
			"travel":
				if true:                          # like the real one: work never waits for a character
					t.state = "active"; bus.send("ToolExecutionStarted", m.id, t.agent, {"task": t.name}, true)
			"active":
				t.left = maxf(0.0, t.left - dt)
				if i == m.hiccup and not m.hiccuped and t.left < t.total * 0.5:
					m.hiccuped = true; t.state = "recovering"; t.wait = 14.0
					bus.send("MissionCheckpointSaved", m.id, "recovery", {"task": t.name}, true); bus.send("AgentRecovering", m.id, "recovery", {"task": t.name, "helping": t.agent}, true)
				elif t.left <= 0.0:
					t.state = "done"; bus.send("AgentTaskCompleted", m.id, t.agent, {"task": t.name}, true)
			"recovering":
				t.wait -= dt
				if t.wait <= 0.0: t.state = "active"; bus.send("AgentTaskCompleted", m.id, "recovery", {"task": "Restored " + t.name}, true)
			"done": done += 1
	m.progress = 1.0 - left / total
	if done == m.tasks.size():
		m.phase = "done"; m.progress = 1.0
		bus.send("MissionCompleted", m.id, "command", {"team": m.team, "seconds": bus.clock - m.started}, true)
