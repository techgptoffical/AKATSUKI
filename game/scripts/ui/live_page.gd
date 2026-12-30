class_name LivePage
extends PanelContainer
## Watching the agents work. Everything here is a recorded fact: events, files, test rounds, screenshots a test machine took.
## Nothing is staged. What cannot be seen is said, and a session is always marked Live, Recorded or Disconnected.
const TABS := [["screen", "Browser"], ["files", "Files"], ["tests", "Tests"], ["shots", "Screenshots"], ["place", "Where it runs"]]
const DIRECT := "direct"          # orders without a mission: opened apps, searches, single questions
var sh: Shell
var sel := ""
var tab := "files"
var file := ""
var _list: VBoxContainer
var _side: Control
var _top: VBoxContainer
var _flow: VBoxContainer
var _tabs: HBoxContainer
var _view: VBoxContainer
var _roll: ScrollContainer
var _main: Control
var _none: Control
var _seen := {}
var _folded := false
var _eye := LiveBrowser.new()
var _screen: VBoxContainer
var _bar: HBoxContainer
var _addr: Label
var _mode: Label
var _known := {}                  # recorded browser pictures: mission -> [{n, at, agent, url, title}]
var _asking := false
var _page := ""                   # the hosted page of the same live view, for the owner's own browser
var _tried := ""
var _left: Control
var _wide := false                 # the live picture alone, without the list of steps
var _deep := false                 # every step, file and test. Off at first: who does what, and how far it is
var _split: Control
var _team: VBoxContainer
var _over: Control
const WORDS := {"planning": "Planning", "briefing": "Starting", "running": "Working", "checking": "Testing", "reporting": "Finishing", "approval": "Waiting for your OK", "done": "Done", "paused": "Paused", "cancelled": "Stopped", "stopped": "Stopped", "failed": "Failed", "cloud": "In the cloud"}

class Sweep extends Control:
	## Somebody is working on it and nobody knows how long it takes: a light that moves, not an invented number.
	var t := 0.0
	func _init() -> void: custom_minimum_size.y = 4; mouse_filter = MOUSE_FILTER_IGNORE; clip_contents = true
	func _process(d: float) -> void: t += d; if is_visible_in_tree(): queue_redraw()
	func _draw() -> void:
		var w := size.x * 0.28; var x := (0.5 - 0.5 * cos(t * 1.7)) * (size.x - w); draw_style_box(Ui.box(Color(1, 1, 1, 0.1), 0, 3), Rect2(Vector2.ZERO, size)); draw_style_box(Ui.box(Color(1, 1, 1, 0.75), 0, 3), Rect2(x, 0, w, size.y))

func setup(s: Shell) -> void:
	sh = s; add_theme_stylebox_override("panel", StyleBoxEmpty.new()); hide(); _list = Ui.col(3); _side = Ui.scroll(_list); _side.size_flags_horizontal = SIZE_FILL; _side.custom_minimum_size.x = 264
	_top = Ui.col(14); _flow = Ui.col(3); _view = Ui.col(10); _tabs = Ui.row(4); _roll = Ui.scroll(Ui.pad(_flow, 0, 0, 12, 12)); var left := Ui.col(12, [Ui.head("What is happening"), _roll]); left.custom_minimum_size.x = 260; left.size_flags_horizontal = SIZE_EXPAND_FILL; left.size_flags_stretch_ratio = 0.8
	_addr = Ui.raw(Ui.clip(Ui.label("", Ui.MID, 13))); _mode = Ui.tag(""); _bar = Ui.row(8); _eye.size_flags_vertical = SIZE_EXPAND_FILL; _eye.custom_minimum_size.y = 300; _screen = Ui.col(10, [Ui.row(10, [_mode, _addr]), _eye, _bar]); _screen.size_flags_vertical = SIZE_EXPAND_FILL; _screen.size_flags_stretch_ratio = 2.2; _screen.hide(); _eye.changed.connect(_eye_says)
	visibility_changed.connect(func(): if not is_visible_in_tree(): _shut())
	var right := Ui.col(12, [_tabs, _screen, Ui.scroll(Ui.pad(_view, 0, 0, 12, 12))]); right.custom_minimum_size.x = 320; right.size_flags_horizontal = SIZE_EXPAND_FILL
	_left = _glass(left); var split := HSplitContainer.new(); split.add_theme_constant_override("separation", 18); split.add_theme_constant_override("minimum_grab_thickness", 16); split.add_theme_icon_override("grabber", ImageTexture.new()); split.size_flags_vertical = SIZE_EXPAND_FILL; split.add_child(_left); split.add_child(_glass(right)); _split = split; _split.hide(); _team = Ui.col(10); _over = Ui.scroll(Ui.pad(_team, 0, 0, 12, 12)); _main = Ui.col(20, [_top, _over, split]); _main.size_flags_horizontal = SIZE_EXPAND_FILL; _main.size_flags_vertical = SIZE_EXPAND_FILL
	_none = Ui.empty("live", "Nothing to watch yet", "As soon as an agent works for you, you see it here: every step, the files as they are written, tests, and screenshots from the test machine. Afterwards the session stays as a recording.", Ui.button("Start a mission", func(): sh.go("missions"), "solid")); _none.size_flags_horizontal = SIZE_EXPAND_FILL
	var head := Ui.row(10, [Ui.title("Live workspace"), Ui.gap(), Ui.tool("sidebar", "Show or hide the sessions", func(): _folded = not _folded; _side.visible = not _folded)]); add_child(Ui.pad(Ui.col(18, [head, Ui.row(26, [_side, _main, _none])]), 36, 28, 28, 24)); _main.get_parent().size_flags_vertical = SIZE_EXPAND_FILL

static func _glass(c: Control) -> Control: var p := Ui.card(c, 16, 0.045); p.size_flags_vertical = SIZE_EXPAND_FILL; p.size_flags_stretch_ratio = c.size_flags_stretch_ratio; return p
func open() -> void: _seen = {}; show(); refresh()

# --- the facts --------------------------------------------------------------------------------------------------------------------------
func sessions() -> Array:
	## Newest first: {id, goal, state, phase, cloud, m}. state is live, recorded or lost.
	var out := []; var c := sh.cloud; var have := {}; var stale: bool = c.trouble != "" or Time.get_unix_time_from_system() - c.last_ok > 180.0
	for x in c.state.get("missions", []):
		have[x.id] = true; var on: bool = x.phase in ["planning", "running", "checking", "reporting"]; out.append({"id": x.id, "goal": str(x.goal), "state": ("lost" if stale else "live") if on else "recorded", "phase": x.phase, "cloud": x, "m": sh.sim.provider.missions.get(x.id, {})})
	for m in sh.sim.provider.missions.values():
		if not have.has(m.id): out.append({"id": m.id, "goal": str(m.goal), "state": "live" if m.phase in ["planning", "briefing", "running"] else ("lost" if m.phase == "cloud" else "recorded"), "phase": m.phase, "cloud": m.get("cloud", {}), "m": m})
	out.sort_custom(func(a, b): return a.id > b.id); var free := _alone()
	if not free.is_empty() or sh.history().any(func(e): return e.type == "ToolUsed" and str(e.get("mission", "")) == ""): out.push_front({"id": DIRECT, "goal": "Quick orders", "state": "live" if not free.is_empty() else "recorded", "phase": "running" if not free.is_empty() else "done", "cloud": {}, "m": {}})
	return out
func _alone() -> Array: return sh.brain.busy.keys().filter(func(s): return sh.brain.people.has(s) and sh.mission_of(s).is_empty())

func _events(x: Dictionary) -> Array:
	## [time, agent, words, good], oldest first.
	var out := []; var id: String = "" if x.id == DIRECT else x.id
	for e in sh.history():
		if str(e.get("mission", "")) != id or not sh.brain.people.has(e.agent): continue
		var s := sh.pages._say(e)
		if s.is_empty() and e.type in ["AgentCoding", "AgentResearching", "AgentWorking"]: s = ["started “%s”" % e.data.get("task", ""), "", true]
		if not s.is_empty(): out.append([str(e.time).substr(11, 5), e.agent, s[0], s[2], str(e.time)])
	for l in sh.cloud.log:
		if l.mission == x.id: out.append([CloudPage._time(l.at), l.agent if sh.brain.people.has(l.agent) else "command", str(l.type) + ("" if l.text == "" else ": " + _names(str(l.text)).left(180)), l.type not in ["paused", "sent back", "limit"], Time.get_datetime_string_from_unix_time(int(l.at) + int(Time.get_time_zone_from_system().bias) * 60)])
	out.sort_custom(func(a, b): return a[4] < b[4]); return out.slice(-160)

func _names(t: String) -> String:
	for k in sh.brain.people: t = t.replace(k + ": ", sh.brain.name_of(k) + ": ")
	return t.strip_edges().replace("\n", ", ")
func _checks(x: Dictionary) -> Array: return x.cloud.get("checks", []) if x.cloud.get("checks") is Array else []
func _folder(x: Dictionary) -> String: return ProjectSettings.globalize_path(sh.sim.provider.root.path_join(x.id))
func _found(dir: String, ends: String) -> Array:
	if not DirAccess.dir_exists_absolute(dir): return []
	var out := Array(DirAccess.get_files_at(dir)).filter(func(f): return f.ends_with(ends)).map(func(f): return dir.path_join(f))
	for d in DirAccess.get_directories_at(dir): out.append_array(_found(dir.path_join(d), ends))
	return out

# --- drawing ----------------------------------------------------------------------------------------------------------------------------
func _new(part: String, key: String) -> bool:
	if _seen.get(part, "?") == key: return false
	_seen[part] = key; return true

func refresh() -> void:
	if not visible: return
	var all := sessions(); _none.visible = all.is_empty(); _main.visible = not all.is_empty(); _side.visible = not all.is_empty() and not _folded and not (_wide and _screen.visible)
	if all.is_empty(): return
	var found := all.filter(func(x): return x.id == sel)
	if found.is_empty(): var on := all.filter(func(x): return x.state == "live"); found = on if not on.is_empty() else all; sel = found[0].id
	var x: Dictionary = found[0]; var open_: bool = _browsing(x)
	if open_ and _tried != x.id: _tried = x.id; tab = "screen"; _deep = true
	if _new("list", "%s%s" % [sel, all.map(func(y): return y.id + y.state + _brief(y))]): _paint_list(all)
	var jobs := _jobs(x); _split.visible = _deep; _over.visible = not _deep
	if _new("top", "%s%s%s%s%s" % [x.id, x.state, x.phase, _deep, _far_along(x)]): _paint_top(x)
	if _new("team", "%s%s%d" % [x.id, jobs, sh.history().size() if x.id == DIRECT else 0]): _paint_team(x, jobs)
	if not _deep: _shut_quietly(); return
	var ev := _events(x)
	if _new("flow", "%s %d %s" % [x.id, ev.size(), ev[-1][2] if not ev.is_empty() else ""]): _paint_flow(ev)
	var files: Dictionary = x.m.get("files", {})
	sh.cloud.watched = x.id if x.state == "live" and _far(x) and tab == "screen" else ""; _look(x, open_)
	if _new("view", "%s %s %d %s %s %d %s" % [x.id, tab + str((x.cloud.commits as Array).size() if x.cloud.get("commits") is Array else 0), int(x.cloud.get("pics", 0)) if tab == "screen" and x.cloud.get("pics", 0) is float else 0, file, files.keys().map(func(f): return "%s%d" % [f, str(files[f]).length()]), _checks(x).size(), x.phase]): _paint_view(x)

func _shut_quietly() -> void: if _screen.visible: _shut()
func _tasks(x: Dictionary) -> Array: return x.cloud.tasks if x.cloud.get("tasks") is Array and not x.cloud.tasks.is_empty() else x.m.get("tasks", [])
func _jobs(x: Dictionary) -> Array:
	## Who does what: [agent, what was given, state, what is going on this moment]. state: done, work, fix, wait, ask or stop.
	var out := []
	if x.id == DIRECT:
		for s in _alone():
			var said_: Array = sh.brain.memory.of(s).talk.filter(func(e): return e.who == "you"); out.append([s, str(said_[-1].text) if not said_.is_empty() else "", "work", str(sh.doing.get(s, "Thinking"))])
		return out
	var t_ := _tasks(x); var on: bool = x.state == "live"; out.append(["command", "", "done" if not t_.is_empty() else ("work" if on else "stop"), "Plans the work and shares it out"])
	for t in t_:
		var st: String = {"done": "done", "active": "work", "recovering": "fix"}.get(str(t.state), "wait"); var note := str(t.get("note", ""))
		if st in ["work", "fix"] and not on: st = "stop"
		if st == "wait" and x.phase in ["done", "cancelled", "stopped", "failed"]: st = "stop"
		if st == "work" and note == "" and x.cloud.is_empty(): note = str(sh.doing.get(t.agent, "")); var mins := int((sh.sim.bus.clock - float(t.get("since", sh.sim.bus.clock))) / 60.0); note = (note if note != "" else "Thinking") + (", %d min" % mins if mins > 0 else "")
		out.append([t.agent if sh.brain.people.has(t.agent) else "command", str(t.name), st, note if st in ["work", "fix"] else ""])
	return out
func _far_along(x: Dictionary) -> Array:
	## [jobs finished, jobs in all]. Counted and never guessed: planning is the first job, a cloud mission also has its test.
	if x.id == DIRECT: return [0, 0]
	var t := _tasks(x); var n := t.size() + 1; var k: int = t.filter(func(y): return y.state == "done").size() + (1 if not t.is_empty() else 0)
	if t.is_empty(): return [0, 0]
	if _far(x): n += 1; k += 1 if x.phase in ["reporting", "done"] else 0
	return [n, n] if x.phase in ["done", "approval"] else [k, n]
static func percent(p: Array) -> int: return int(floor(100.0 * p[0] / p[1])) if p[1] > 0 else 0
func _brief(x: Dictionary) -> String:
	if x.state == "lost": return "No connection"
	if x.id == DIRECT: var f := _alone(); return "Nobody is busy" if f.is_empty() else ("%s is working" % sh.brain.name_of(f[0]) if f.size() == 1 else "%d agents are working" % f.size())
	var p := _far_along(x); return "%d%% done" % percent(p) if x.phase in ["running", "checking", "reporting"] and p[1] > 0 else WORDS.get(x.phase, "Working")

static func _pill(state: String) -> Control: return Ui.tag({"live": "Live", "recorded": "Recorded", "lost": "Disconnected"}[state], Ui.ACT if state == "live" else (Ui.TXT if state == "lost" else Ui.MID))

func _paint_list(all: Array) -> void:
	Ui.clear(_list)
	for x in all.slice(0, 40):
		var on: bool = x.id == sel; var b := Ui.button("", func(): sel = x.id; file = ""; refresh(), "quiet"); b.custom_minimum_size.y = 62; b.size_flags_horizontal = SIZE_EXPAND_FILL
		for k in [["normal", 0.11 if on else 0.0], ["hover", 0.14 if on else 0.06], ["pressed", 0.16]]: b.add_theme_stylebox_override(k[0], Ui.box(Color(1, 1, 1, k[1]), 10, 14))
		var v := Ui.wide(Ui.col(1, [_goal(x, Ui.clip(Ui.label(x.goal.replace("\n", " "), Ui.TXT if on else Ui.MID, 14, 500))), Ui.label(_brief(x), Ui.MID if x.state == "live" else Ui.DIM, 12)] + ([Ui.meter(percent(_far_along(x)) / 100.0, 3)] if x.state == "live" and x.id != DIRECT else []))); v.size_flags_vertical = SIZE_SHRINK_CENTER; var r := Ui.row(11, [Ui.dot(Ui.ACT if x.state == "live" else Color(1, 1, 1, 0.25), 8), v] + ([Ui.glyph("cloud", 15, Ui.DIM)] if _far(x) else [])); r.set_anchors_and_offsets_preset(PRESET_FULL_RECT, PRESET_MODE_MINSIZE, 12); r.mouse_filter = MOUSE_FILTER_IGNORE; b.add_child(r); _list.add_child(b)
func _far(x: Dictionary) -> bool: return not x.cloud.is_empty()

func _paint_top(x: Dictionary) -> void:
	Ui.clear(_top); var lp := sh.sim.provider; var g: Control = _goal(x, Ui.clip(Ui.label(x.goal.replace("\n", " "), Ui.TXT, 18, 600))); var h := Ui.row(10, [_pill(x.state), g]); _top.add_child(h)
	if _far(x) and x.phase in ["planning", "running", "checking", "reporting"]: h.add_child(Ui.button("Stop", func(): sh.cloud.stop(x.id), "", "stop"))
	elif _far(x) and x.phase in ["paused", "stopped"]: h.add_child(Ui.button("Continue", func(): sh.cloud.resume(x.id), "solid", "play"))
	elif x.id == DIRECT and x.state == "live": h.add_child(Ui.button("Stop", func(): for s in _alone(): sh.front.stop(s), "", "stop"))
	elif x.phase in ["planning", "briefing", "running"]: h.add_child(Ui.button("Pause", func(): lp.pause(x.id); refresh(), "", "pause")); h.add_child(Ui.button("Stop", func(): lp.cancel(x.id); refresh(), "", "stop"))
	elif x.phase == "paused": h.add_child(Ui.button("Continue", func(): if not lp.resume(x.id): sh.toast("Connect an AI service first.", true), "solid", "play"))
	if x.phase == "approval" or x.m.get("phase", "") == "approval": h.add_child(Ui.button("Do not save", func(): lp.approve(x.id, false))); h.add_child(Ui.button("Save to Documents", func(): lp.approve(x.id, true), "solid", "check"))
	h.add_child(Ui.button("Overview" if _deep else "Details", func(): _deep = not _deep; _seen.erase("view"); refresh(), "quiet"))
	var p := _far_along(x)
	if p[1] > 0:
		var m := Ui.meter(percent(p) / 100.0, 8); m.size_flags_horizontal = SIZE_EXPAND_FILL; m.size_flags_vertical = SIZE_SHRINK_CENTER
		_top.add_child(Ui.row(16, [Ui.raw(Ui.label("%d%%" % percent(p), Ui.TXT, 30, 600)), m, Ui.label("%d of %d jobs done" % p, Ui.MID, 14)]))
	var note := str(x.m.get("note", "")) if str(x.m.get("note", "")) != "" else str(x.cloud.get("note", ""))
	if note != "" and x.phase in ["paused", "running", "checking"]: _top.add_child(Ui.clip(Ui.label(note, Ui.MID, 14)))

func _paint_team(x: Dictionary, jobs: Array) -> void:
	## One line for each agent: the face, what was given, and a bar. Working first, then what waits, then what is finished.
	Ui.clear(_team); var rank := {"fix": 0, "work": 0, "ask": 0, "wait": 1, "stop": 2, "done": 3}; var l := []
	for i in jobs.size(): l.append([rank[jobs[i][2]] * 100 + i, jobs[i]])
	l.sort_custom(func(a, b): return a[0] < b[0]); for j in l: _team.add_child(_worker(x, j[1]))
	if x.id != DIRECT: return
	if jobs.is_empty(): _team.add_child(Ui.text("Nobody is busy right now. Give an order, and you see here who does it.", Ui.DIM))
	var ev := _events(x).slice(-6); ev.reverse()
	if not ev.is_empty(): _team.add_child(Ui.pad(Ui.head("Finished"), 4, 14, 0, 2))
	for e in ev: _team.add_child(Ui.pad(Ui.row(12, [Ui.face(sh.brain.people[e[1]], 26, 0.5), Ui.clip(Ui.label(str(e[2]).left(1).to_upper() + str(e[2]).substr(1), Ui.MID, 14)), Ui.glyph("check" if e[3] else "alert", 16, Ui.MID if e[3] else Ui.TXT), Ui.label(e[0], Ui.DIM, 12)]), 6, 3, 6, 3))

func _worker(x: Dictionary, j: Array) -> Control:
	var a: Dictionary = sh.brain.people[j[0]]; var on: bool = j[2] in ["work", "fix"]; var word: String = {"done": "Done", "work": "Working", "fix": "Repairing", "wait": "Waiting for their turn", "stop": "Stopped"}[j[2]]
	var given := Ui.clip(Ui.label(j[1].replace("\n", " ") if j[1] != "" else j[3], Ui.TXT if on else Ui.MID, 14))
	if j[1] != "": Ui.raw(given)
	var bar: Control = Sweep.new() if on else Ui.meter(1.0 if j[2] == "done" else 0.0, 4); var right := Ui.row(8, [Ui.glyph("check", 17, Ui.MID)] if j[2] == "done" else []); right.add_child(Ui.label(word, Ui.TXT if on else Ui.DIM, 13, 600 if on else 400))
	if x.id == DIRECT: right.add_child(Ui.tool("stop", "Stop", func(): sh.front.stop(j[0])))
	var v := Ui.wide(Ui.col(7, [Ui.row(12, [Ui.wide(Ui.col(0, [Ui.label(a.display_name, Ui.TXT if on else Ui.MID, 15, 600), given])), right]), bar] + ([Ui.clip(Ui.label(j[3], Ui.DIM, 12))] if on and j[1] != "" and j[3] != "" else [])))
	var f := Ui.face(a, 46, 0.5); f.size_flags_vertical = SIZE_SHRINK_CENTER
	if not on: f.modulate.a = 0.62
	return Ui.card(Ui.row(16, [f, v]), 14, 0.075 if on else 0.03)

func _paint_flow(ev: Array) -> void:
	Ui.clear(_flow)
	if ev.is_empty(): _flow.add_child(Ui.text("No step has been recorded for this session.", Ui.DIM))
	for e in ev:
		var a: Dictionary = sh.brain.people[e[1]]; var w := Ui.wide(Ui.col(0, [Ui.label(a.display_name, Ui.TXT, 13, 600), Ui.text(str(e[2]).left(1).to_upper() + str(e[2]).substr(1), Ui.MID, 13)])); var f := Ui.face(a, 28, 0.5); f.size_flags_vertical = SIZE_SHRINK_BEGIN; var at := Ui.label(e[0], Ui.DIM, 12); at.size_flags_vertical = SIZE_SHRINK_BEGIN; _flow.add_child(Ui.pad(Ui.row(11, [f, w] + ([] if e[3] else [Ui.glyph("alert", 16, Ui.TXT)]) + [at]), 0, 5, 0, 5))
	await get_tree().process_frame; await get_tree().process_frame; _roll.scroll_vertical = int(_roll.get_v_scroll_bar().max_value)

func _paint_view(x: Dictionary) -> void:
	Ui.clear(_tabs); Ui.clear(_view); var files: Dictionary = x.m.get("files", {})
	for t in TABS:
		var b := Ui.button(t[1], func(): tab = t[0]; refresh(), "quiet"); _tabs.add_child(b)
		if t[0] == tab: b.add_theme_stylebox_override("normal", Ui.box(Ui.HOVER, 12, Ui.ROUND, Color.TRANSPARENT, 7)); b.add_theme_color_override("font_color", Ui.TXT)
	match tab:
		"screen": _pictures(x)
		"files":
			_changes(x)
			if files.is_empty(): _say("No file has been written yet." if x.state == "live" else ("Files of a cloud mission arrive here when it is finished." if _far(x) else "This session wrote no files.")); return
			if not files.has(file): file = files.keys()[-1]
			var names := HFlowContainer.new(); names.add_theme_constant_override("h_separation", 6); names.add_theme_constant_override("v_separation", 6); _view.add_child(names)
			for f in files: var b := Ui.button(f, func(): file = f; refresh(), "" if f == file else "quiet"); b.add_theme_font_size_override("font_size", 13); names.add_child(b)
			var body := str(files[file]); var code := RichTextLabel.new(); Ui.raw(code); code.layout_direction = Control.LAYOUT_DIRECTION_LTR; code.fit_content = true; code.selection_enabled = true; code.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY; code.text = body.left(24000); code.add_theme_color_override("default_color", Ui.MID); code.add_theme_font_size_override("normal_font_size", 13); code.add_theme_constant_override("line_separation", 3); var mono := SystemFont.new(); mono.font_names = PackedStringArray(["Cascadia Mono", "Consolas"]); code.add_theme_font_override("normal_font", mono)
			var p := PanelContainer.new(); p.add_theme_stylebox_override("panel", Ui.box(Ui.WELL, 14, 12)); p.add_child(code); _view.add_child(p); var n := body.count("\n") + 1; _view.add_child(Ui.row(8, [Ui.label("%d line%s, %s" % [n, "" if n == 1 else "s", String.humanize_size(body.to_utf8_buffer().size())], Ui.DIM, 12), Ui.gap(), Ui.button("Open large", func(): sh.read_file(file, body), "quiet", "expand")]))
		"tests":
			var n := 0
			for c in _checks(x):
				n += 1; var good: bool = c.get("report") is Dictionary and c.report.ok; var v := Ui.col(8, [Ui.row(9, [Ui.glyph("check" if good else "alert", 17, Ui.TXT), Ui.head("Round %d" % n), Ui.gap()])]); _view.add_child(Ui.card(v, 14, 0.04))
				if c.get("url", "") != "": v.get_child(0).add_child(Ui.button("Log on GitHub", func(): OS.shell_open(c.url), "quiet", "link_out"))
				if c.get("report") is Dictionary: for s in c.report.steps: v.add_child(Ui.row(9, [Ui.glyph("check" if s.ok else "close", 15, Ui.MID if s.ok else Ui.TXT), Ui.label("%s %s" % [s.name, "passed" if s.ok else "failed"], Ui.MID if s.ok else Ui.TXT, 13)]))
				else: v.add_child(Ui.text(str(c.get("why", "The machine gave no result.")), Ui.MID, 13))
			var logs := _found(_folder(x).path_join("tests"), ".txt")
			for f in logs: _view.add_child(Ui.button(f.get_file(), func(): sh.read_file(f.get_file(), FileAccess.get_file_as_string(f)), "", "file")); _view.get_child(-1).size_flags_horizontal = SIZE_SHRINK_BEGIN
			var checked: Array = x.m.get("tasks", []).filter(func(t): return t.has("faults"))
			if not checked.is_empty(): _view.add_child(Ui.head("File check on this PC"))
			for t in checked: _view.add_child(Ui.text("%s: %s" % [t.name, "no faults" if t.faults.is_empty() else "; ".join(t.faults)], Ui.MID, 13))
			if n == 0 and logs.is_empty() and checked.is_empty(): _say("No test has run in this session. Cloud missions are built and tested on a clean GitHub machine, and its results appear here.")
		"shots":
			var pics := _found(_folder(x).path_join("tests"), ".png")
			if pics.is_empty(): _say("No screenshots. They are taken by the test machine when a cloud mission opens the finished page in Chrome."); return
			_view.add_child(Ui.text("Taken by the GitHub test machine. These are recordings, not a live picture.", Ui.DIM, 13))
			for p in pics.slice(0, 12): _view.add_child(sh._thumbs([p], 230.0)); _view.add_child(Ui.label(str(p).get_file(), Ui.DIM, 12))
		"place": _place(x)

# --- the browser in the cloud -----------------------------------------------------------------------------------------------------------
func _browsing(x: Dictionary) -> bool: return x.state == "live" and x.cloud.get("browser") is Dictionary and Time.get_unix_time_from_system() - float(x.cloud.browser.last) < 150.0
func _shut() -> void: _eye.stop(); _screen.hide(); _room(); _page = ""; sh.cloud.watched = ""
func _look(x: Dictionary, on: bool) -> void:
	## Opens the live picture while the agent's browser is open, and closes it with it.
	if tab != "screen" or not on:
		if _screen.visible: _shut()
		return
	if _screen.visible and _eye.get_meta("id", "") == x.id and _eye.state in ["opening", "live"] or _asking: return
	_asking = true; var v := await sh.cloud.view(x.id); _asking = false; if not is_visible_in_tree() or sel != x.id or tab != "screen": return
	if not v.get("ok", false) or not _eye.start(str(v.get("ws", "")), minf(float(v.until), Time.get_unix_time_from_system() + 300.0), sh.cloud.testing): _shut(); return
	_eye.set_meta("id", x.id); _eye.url = str(v.url); _page = str(v.get("page", "")); _screen.show(); _room(); _eye_says()
func _room() -> void:
	## The picture gets most of the page while it is live.
	var on := _screen.visible; _left.size_flags_stretch_ratio = 0.42 if on else 0.8; _left.visible = not (on and _wide); if sh: _side.visible = not _folded and not (on and _wide) and _main.visible
func _eye_says() -> void:
	if _eye.state == "ended": if _screen.visible: _screen.hide(); _room(); _seen.erase("view")
	_mode.text = "Your hands" if _eye.steer else ("Live" if _eye.state == "live" else "Connecting"); _addr.text = _eye.url
	Ui.clear(_bar); if _eye.state != "live": return
	_bar.add_child(Ui.text("You control this browser now. The agent waits, at most three minutes." if _eye.steer else "This is the agent's own browser in your Cloudflare account, as it is right now.", Ui.DIM, 12))
	_bar.add_child(Ui.button("Give it back" if _eye.steer else "Take over", _swap, "solid" if _eye.steer else "", "check" if _eye.steer else "cursor"))
	_bar.add_child(Ui.tool("collapse" if _wide else "expand", "Show the steps again" if _wide else "Show only the browser", func(): _wide = not _wide; _room(); _eye_says()))
	if _page.begins_with("https://live.browser.run/"): _bar.add_child(Ui.tool("link_out", "Open this live view in your own browser", func(): OS.shell_open(_page)))
func _swap() -> void:
	var on := not _eye.steer; var ok := await sh.cloud.hands(str(_eye.get_meta("id", "")), on); if on and not ok: sh.toast("The browser could not be taken over. It may have been closed already.", true); return
	_eye.steer = on and _eye.state == "live"; _eye.queue_redraw(); _eye_says(); if _eye.steer: _eye.grab_focus()

func _pictures(x: Dictionary) -> void:
	var n := int(x.cloud.get("pics", 0)) if x.cloud.get("pics", 0) is float or x.cloud.get("pics", 0) is int else 0
	if n == 0:
		if not _browsing(x): _say("No agent has used a browser in this session. Cloud missions open one when reading a page is not enough. It is a real Chrome in your own Cloudflare account, free for about ten minutes a day." if _far(x) else "Browsers in the cloud belong to cloud missions. On this PC an agent uses your own screen, where you see it yourself.")
		return
	var id: String = x.id; _view.add_child(Ui.row(8, [Ui.head("Recorded steps"), Ui.gap(), Ui.label("%d picture%s" % [n, "" if n == 1 else "s"], Ui.DIM, 12)])); var holder := Ui.col(12); _view.add_child(holder)
	if (_known.get(id, []) as Array).size() < mini(n, 24): var v := await sh.cloud.view(id); if v.get("shots") is Array: _known[id] = v.shots
	if not is_instance_valid(holder) or not holder.is_inside_tree(): return
	var all: Array = _known.get(id, []).duplicate(); all.reverse()
	if all.is_empty(): holder.add_child(Ui.text("The pictures could not be loaded.", Ui.DIM)); return
	for s in all.slice(0, 12):
		var p := await sh.cloud.shot(id, int(s.n)); if not is_instance_valid(holder) or not holder.is_inside_tree(): return
		if p == "": continue
		var who: Dictionary = sh.brain.people.get(s.agent, {}); holder.add_child(Ui.col(6, [sh._thumbs([p], 190.0), Ui.row(8, [Ui.label(CloudPage._time(float(s.at)), Ui.DIM, 12), Ui.raw(Ui.clip(Ui.label("%s, %s" % [who.get("display_name", ""), s.title if s.title != "" else s.url], Ui.MID, 13)))])]))

func _changes(x: Dictionary) -> void:
	## What the cloud has really written into the owner's repository so far. Each line opens that change with all its lines on GitHub.
	var all = x.cloud.get("commits", []); if not all is Array or all.is_empty() or str(x.cloud.get("repo", "")) == "": return
	var v := Ui.col(4, [Ui.row(8, [Ui.head("Changes on GitHub"), Ui.gap(), Ui.label(str(x.cloud.get("branch", "")), Ui.DIM, 12)])])
	for c in all.slice(-8):
		var web: String = "https://github.com/%s/commit/%s" % [x.cloud.repo, c.sha]; v.add_child(Ui.row(8, [Ui.label(CloudPage._time(float(c.at)), Ui.DIM, 12), Ui.raw(Ui.clip(Ui.label("%s: %s" % [c.agent, str(c.message).get_slice("\n", 0)], Ui.MID, 13))), Ui.tool("link_out", "Show the changed lines on GitHub", func(): OS.shell_open(web), 28, 16)]))
	if x.cloud.get("pr") is Dictionary and str(x.cloud.pr.get("url", "")).begins_with("https://github.com/"): v.add_child(Ui.button("Open the pull request", func(): OS.shell_open(x.cloud.pr.url), "", "link_out")); v.get_child(-1).size_flags_horizontal = SIZE_SHRINK_BEGIN
	_view.add_child(Ui.card(v, 14, 0.04))
func _say(t: String) -> void: _view.add_child(Ui.text(t, Ui.DIM))
func _place(x: Dictionary) -> void:
	## Said as it is: which machines take part, and what each one can and cannot do.
	var rows := [["This PC", "Runs the app. Agents think through the AI services you connected and write files into the mission's own folder. %s can use programs here when you allow it." % sh.brain.name_of("desktop"), "In use" if not _far(x) else "Not needed"]]
	rows.append(["Cloudflare Workers", "Plans, thinks and keeps the state while this PC is off. It is not a computer with a screen, so there is no desktop to look at.", "In use" if _far(x) else ("Connected" if sh.cloud.connected() else "Not connected")]); rows.append(["GitHub test machine", "A clean Linux machine that builds and tests the files, then is thrown away. You see its log, results and screenshots.", "%d round%s" % [_checks(x).size(), "" if _checks(x).size() == 1 else "s"] if _far(x) else "Cloud missions only"]); var c := sh.cloud; var u: Array = c.allowance().filter(func(a): return a.id == "browser")
	rows.append(["Cloudflare Browser Run", "A real Chrome in your own account. You can watch it live and take it over. It closes when a step ends, after 90 quiet seconds, or after 4 minutes.", "Not connected" if not c.connected() else ("Needs the engine update" if u.is_empty() else "%d of %d seconds left today" % [int(maxf(0.0, u[0].stop - u[0].used)), int(u[0].stop)])])
	for i in rows.size():
		if i > 0: _view.add_child(Ui.rule())
		_view.add_child(Ui.row(14, [Ui.wide(Ui.col(2, [Ui.label(rows[i][0], Ui.TXT, 14, 550), Ui.text(rows[i][1], Ui.DIM, 13)])), Ui.tag(rows[i][2])]))
func _goal(x: Dictionary, c: Control) -> Control: return c if x.id == DIRECT else Ui.raw(c)
