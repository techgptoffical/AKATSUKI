class_name PixelScreen
extends Node2D
## One monitor, drawn at native pixels with a 3x5 font. Content is real app state: source code, mission graph, events, runtime.
const TXT := Color("b9c6d2"); const DIM := Color("5b6f82"); const RED := Color("eef1f4"); const OK := Color("7fb58f"); const AMB := Color("e0a660"); const BLU := Color("7fb0dc")
const KEYS := ["FUNC", "VAR", "CONST", "FOR", "IN", "IF", "ELIF", "ELSE", "MATCH", "RETURN", "EXTENDS", "CLASS_NAME", "AND", "OR", "NOT", "TRUE", "FALSE"]
static var code: PackedStringArray
var kind := ""
var rect := Rect2()
var sim: Simulation
var who: PixelResident
var font: Texture2D
var typed := 0.0
var line := 30
var wait := 0.0

func _ready() -> void:
	font = load("res://assets/pixel/studio/font.png"); position = rect.position
	if code.is_empty():
		for l in FileAccess.get_file_as_string("res://data/screens/code.txt").replace("\t", " ").split("\n"): if l.strip_edges() != "" and not l.strip_edges().begins_with("#"): code.append(l)

func _process(dt: float) -> void:
	if kind == "main" and who and who.anim == "type": typed += dt * 9.0
	if typed > 22.0: typed = 0.0; line = (line + 1) % code.size()
	wait -= dt
	if wait <= 0.0: wait = 0.12 if kind == "main" else 0.4; queue_redraw()

func w(x: float, y: float, s: String, c := TXT, cap := 99) -> float:
	s = s.to_upper().left(cap)
	for i in s.length():
		var k := s.unicode_at(i) - 32
		if k > 0 and k < 96: draw_texture_rect_region(font, Rect2(x + i * 4, y, 3, 5), Rect2(k % 16 * 3, k / 16 * 5, 3, 5), c)
	return x + s.length() * 4
func r(x: float, y: float, ww: float, h: float, c: Color) -> void: draw_rect(Rect2(x, y, ww, h), c)
func mission() -> Dictionary: var v := sim.provider.missions.values(); return {} if v.is_empty() else v[-1]
func online() -> bool: var p := sim.provider; return p.router != null and p.router.online()
func paid() -> bool: var p := sim.provider; return p.router != null and p.router.cfg.paid.values().has(true)
func hue(s: String) -> Color: return {"done": OK, "active": RED, "recovering": AMB, "travel": BLU}.get(s, DIM)

func _draw() -> void:
	match kind:
		"main": _code()
		"board": _board()
		"log": _log()
		"term": _term()
		"plan": _plan()
		"house": _house()
		"roster": _roster()
		"gate": _gate()
		"events": _events()
		"score": _score()
		_: _agent(kind.get_slice(":", 1))

func _code() -> void:
	## The monitor stands at an angle: every column keeps whole pixels and only shifts vertically.
	for row in 8:
		var s := code[(line + row) % code.size()].to_upper().left(19); var cur := row == 6; var x := 0; var i := 0
		if row == 7: break
		while i < s.length():
			var j := i + 1; var c := Color("8ea0b2")
			if s[i].is_valid_identifier():
				while j < s.length() and s[j].is_valid_identifier(): j += 1
				c = RED if s.substr(i, j - i) in KEYS else (BLU if j < s.length() and s[j] == "(" else TXT)
			elif s[i] == "\"":
				while j < s.length() and s[j] != "\"": j += 1
				j = mini(j + 1, s.length()); c = OK
			elif s[i].is_valid_int(): c = AMB
			for k in range(i, j):
				x = 3 + k * 4
				if cur and k > int(typed): continue
				w(x, _slant(x, row), s[k], c)
			i = j
		if cur: x = 3 + mini(int(typed), s.length()) * 4; r(x, _slant(x, row), 2, 6, AMB)
	for x in 80: r(x, _slant(x, 7) - 1, 1, 6, Color("2a0f17"))
	var m := mission(); var st: String = "MAIN " + (m.id if not m.is_empty() else "IDLE")
	for k in st.length(): w(3 + k * 4, _slant(3 + k * 4, 7), st[k], AMB)

func _slant(x: float, row: int) -> float: var f := x / 81.0; return roundf(lerpf(15.0, 3.0, f) + row * lerpf(6.0, 8.6, f))

func _board() -> void:
	var m := mission(); w(4, 4, "MISSION CONTROL", TXT); w(120, 4, "AI LIVE" if online() else " AI OFF", OK if online() else DIM); r(4, 11, 142, 1, Color("20384c"))
	if m.is_empty():
		w(4, 18, "NO MISSION RUNNING", DIM); w(4, 27, "GIVE THE TEAM A GOAL" if online() else "CONNECT AN AI SERVICE TO BEGIN", BLU)
		return
	w(4, 15, str(m.goal), BLU, 30); w(126, 15, "%3d%%" % int(m.progress * 100), TXT); r(4, 22, 142, 2, Color("16293a")); r(4, 22, int(142 * m.progress), 2, RED)
	for i in mini(m.tasks.size(), 8):
		var t: Dictionary = m.tasks[i]; var y := 27 + i * 7; r(4, y + 1, 3, 3, hue(t.state)); w(10, y, t.name, TXT if t.state != "waiting" else DIM, 23); r(102, y + 1, 43, 3, Color("16293a")); r(102, y + 1, int(43 * (1.0 - t.left / t.total)), 3, hue(t.state))

const SAID := {"MissionAssigned": "NEW MISSION", "AgentPlanning": "MADE THE PLAN", "AgentCollaborating": "MEETING", "ToolUsed": "DID", "AgentTaskCompleted": "FINISHED", "AgentRecovering": "REPAIRS", "WaitingForApproval": "ASKS YOU", "ApprovalResolved": "YOU ANSWERED", "MissionCompleted": "MISSION DONE", "MissionCancelled": "STOPPED", "MissionFailed": "PAUSED"}
func _news(n: int) -> Array:
	## The last things that really happened, in words.
	return sim.bus.log.filter(func(e): return SAID.has(e.type) or e.type.begins_with("AgentWork") or e.type in ["AgentCoding", "AgentResearching"]).slice(-n)

func _log() -> void:
	w(3, 3, "EVENTS", TXT); r(3, 10, 56, 1, Color("20384c")); var ev := _news(7)
	if ev.is_empty(): w(3, 14, "WAITING...", DIM)
	for i in ev.size():
		var e: Dictionary = ev[i]; var y := 14 + i * 13; w(3, y, SAID.get(e.type, "WORKS ON"), RED if e.type in ["AgentRecovering", "WaitingForApproval"] else (OK if "Complete" in e.type else BLU), 14); w(3, y + 6, str(e.data.get("task", e.agent)), DIM, 14)

func _term() -> void:
	var l := ["$ STATUS", "%d MISSIONS" % sim.provider.missions.size(), Time.get_time_string_from_system().left(5), "11 AGENTS", "AI LIVE" if online() else "AI OFF", "FREE ONLY" if not paid() else "PAID ON", "", ">" + ("_" if int(sim.bus.clock * 2) % 2 == 0 else "")]
	for i in l.size(): w(3, 3 + i * 6.0, l[i], OK if l[i].begins_with("$") else TXT, 11)

func _agent(slot: String) -> void:
	## Workspace display: what this resident is doing right now.
	var a: Agent = sim.by_slot[slot]; var cap := int(rect.size.x / 4) - 1; w(3, 3, a.info.display_name, TXT, cap); r(3, 10, rect.size.x - 6, 1, Color("20384c")); w(3, 14, a.state, RED if a.mode == "mission" else OK, cap); var said := a.label; var cut := said.left(cap + 1).rfind(" ") if said.length() > cap else said.length(); w(3, 21, said.left(cut), DIM, cap); w(3, 28, said.substr(cut).strip_edges(), DIM, cap); var y := 36.0
	for m in sim.provider.missions.values():
		if m.phase in ["done", "cancelled", "paused"]: continue
		for t in m.tasks:
			if t.agent != slot or y >= rect.size.y - 12: continue
			w(3, y, t.name, BLU, cap); r(3, y + 7, rect.size.x - 6, 2, Color("16293a")); r(3, y + 7, int((rect.size.x - 6) * (1.0 - t.left / t.total)), 2, hue(t.state)); y += 13
	if y > 36.0: return
	for i in int(rect.size.x / 4) - 2: var h := 2 + int(6.0 * absf(sin(i * 0.7 + sim.bus.clock * 0.6 + slot.length()) * sin(i * 0.23 + sim.bus.clock * 0.2))); r(4 + i * 4, rect.size.y - 4 - h, 2, h, Color("2f6a8c"))

func _plan() -> void:
	## Cross-section of the house with everyone's true position.
	var k := (rect.size - Vector2(8, 16)) / sim.house.size; w(4, 4, "RESIDENCE", TXT)
	for id in sim.house.rooms: var q: Rect2 = sim.house.rooms[id].rect; draw_rect(Rect2((q.position * k + Vector2(4, 13)).floor() + Vector2(0.5, 0.5), (q.size * k).floor()), Color("24485f"), false, 1.0)
	for a in sim.agents: var p := (House.to_px(a.global_position) * k + Vector2(4, 11)).floor(); r(p.x, p.y, 2, 2, RED if a.mode == "mission" else AMB)

func _house() -> void: _plan()

func _roster() -> void:
	for i in sim.agents.size(): var a: Agent = sim.agents[i]; var x := 3 + (i % 4) * 15; var y := 3 + (i / 4) * 13; r(x, y, 12, 10, Color("12263a")); r(x, y, 12, 2, Color(a.info.color)); r(x + 4, y + 5, 4, 3, RED if a.mode == "mission" else OK)

func _gate() -> void:
	var held := sim.provider.missions.values().filter(func(m): return m.phase == "approval").size(); w(3, 4, "APPROVALS", TXT); w(3, 13, "%d WAITING" % held, RED if held else OK); w(3, 24, "FREE ONLY" if not paid() else "PAID ON", DIM); w(3, 31, "AI LIVE" if online() else "AI OFF", DIM)

func _events() -> void:
	var ev := _news(5); w(4, 3, "LATEST WORK" if not ev.is_empty() else "NO WORK YET", TXT)
	for i in ev.size(): w(4, 10 + i * 6, "%s %s %s" % [sim.by_slot[ev[i].agent].info.display_name if sim.by_slot.has(ev[i].agent) else "", SAID.get(ev[i].type, "WORKS ON"), str(ev[i].data.get("task", ""))], BLU if i < ev.size() - 1 else AMB, 74)

func _score() -> void:
	w(4, 4, "PLAYING NOW", TXT); var y := 14
	for a in sim.agents:
		if a.state == "Gaming" and y < 54:
			w(4, y, a.info.display_name, AMB, 24); y += 8
	if y == 14: w(4, 14, "NOBODY YET", DIM)
