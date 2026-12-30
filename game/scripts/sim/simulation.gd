class_name Simulation
extends Node3D
## Owns the residents and turns events into movement. step(dt) is deterministic for a seed, so tests can fast-forward it.
signal ready_to_run
var house: House
var seed_value := 7
var agents: Array[Agent] = []
var by_slot := {}
var bus := EventBus.new()
var provider := LiveProvider.new()
var stats := {}
var faults: Array[String] = []
var running := false
var _beds := {}
var speed := 1.0

func begin(h: House) -> void:
	house = h
	provider.bus = bus
	bus.event.connect(_on_event)
	var data: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/agents.json")).agents
	var beds := house.slots.filter(func(s): return s.kind == "bed")
	var names = JSON.parse_string(FileAccess.get_file_as_string(cast_dir().path_join("names.json"))) if FileAccess.file_exists(cast_dir().path_join("names.json")) else {}
	for i in data.size():
		if names is Dictionary and names.get(data[i].slot) is String: data[i].display_name = names[data[i].slot].left(24)
		var a := Agent.new()
		add_child(a)
		a.setup(data[i], self, house)
		agents.append(a); by_slot[a.slot_name] = a; stats[a.slot_name] = {}; _beds[a.slot_name] = beds[i]
		a.global_position = house.spawn(i); a.timer = 0.3 + i * 0.7
	running = true
	ready_to_run.emit()

static func cast_dir() -> String:
	## Optional characters folder: beside the app when exported, beside the project while developing.
	return ProjectSettings.globalize_path("res://").path_join("../characters").simplify_path() if OS.has_feature("editor") else OS.get_executable_path().get_base_dir().path_join("characters")

func bed_of(s: String) -> Dictionary: return _beds[s]

func _process(delta: float) -> void:
	if not running: return
	step(minf(delta, 0.1) * speed)

func step(dt: float) -> void:
	bus.clock += dt
	provider.step(dt, func(s): return by_slot[s].at_work())
	_duties(dt)
	for a in agents: a.step(dt)

func find_partner(a: Agent, s: Dictionary) -> Dictionary:
	var other := {}
	for o in a.house.slots:
		if o.kind == s.kind and o.room == s.room and o.id != s.id and o.taken == "": other = o
	if other.is_empty(): return {}
	var best: Agent
	var top := 0.25
	for b in agents:
		if b == a or b.house != a.house or b.mode != "free" or b.partner or not b._exit.is_empty() or b.state in ["Sleeping", "Eating", "Bathroom", "Walking"]: continue
		var u: float = b.info.likes.get("social" if s.kind == "chat" else "game", 0.4) * 0.6 + (1.0 - b.needs.social) - 0.5 * b.history.count(s.kind)
		if u > top: top = u; best = b
	return {} if best == null else {"agent": best, "slot": other}

func work_slot(who: String) -> Dictionary:
	var a: Agent = by_slot[who]
	for s in a.house.slots: if s.kind == "work" and a.owner_of(s) == who: return s
	return {}

var _look := 0.0
func _duties(dt: float) -> void:
	## Five times a second everyone's duty is compared with the real work. Leisure stops at once when there is some, and never starts before it ends.
	_look -= dt
	if _look > 0.0: return
	_look = 0.2; var all := Duty.read(provider)
	for a in agents:
		var d: Dictionary = all.get(a.slot_name, {})
		if d.is_empty():
			if a.mode == "mission": a.leave_work(_ending(a))
		else: _assign(a, d)

func _ending(a: Agent) -> String:
	if a.outcome != "" or a.duty.get("mission", "") != "": return a.outcome
	var b = provider.get("brain"); return "" if b == null or not b.went.has(a.slot_name) else ("done" if b.went[a.slot_name] else "failed")

func _assign(a: Agent, d: Dictionary) -> void:
	var st: String = "Researching" if d.do == "work" and a.slot_name == "research" else Duty.STATE[d.do]; var was := a.duty; a.duty = d
	if a.mode == "mission":
		if was.get("do", "") != d.do or was.get("label", "") != d.label: a.outcome = ""
		a.label = d.label; a.on_arrive["label"] = d.label; a.on_arrive["state"] = st
		if a.seated and a.activation <= 0.0 and a.state != st: a._state(st)
		return
	a.mode = "mission"; a.outcome = ""; var s := work_slot(a.slot_name); var b = provider.get("brain")
	if b: b.went.erase(a.slot_name)
	if s.is_empty(): return
	if s.taken not in ["", a.slot_name]: by_slot[s.taken].release()
	if not a.go(s, {"label": d.label, "state": st, "travel_state": "Preparing", "seconds": 1e9, "activate": d.do in ["work", "recover"], "ack": true}): faults.append("%s could not reach %s/%s" % [a.slot_name, s.room, s.kind])

func _on_event(e: Dictionary) -> void:
	## Events only tell how a piece of work ended. Who works, waits or is free comes from the work itself.
	match e.type:
		"AgentTaskCompleted": if by_slot.has(e.agent): by_slot[e.agent].outcome = "done"
		"MissionCompleted": for w in e.data.team: by_slot[w].outcome = "done"
		"MissionFailed": for w in e.data.team: by_slot[w].outcome = "" if str(e.data.get("why", "")) in ["Paused by you", "It moves to the cloud"] else "failed"
