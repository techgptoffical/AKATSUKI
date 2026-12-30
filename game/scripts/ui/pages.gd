class_name Pages
extends PanelContainer
## Full pages beside the sidebar: Missions and Activity. Settings has its own file.
var sh: Shell
var sel := ""
var filter := "all"
var _left: VBoxContainer
var _right: VBoxContainer
var _seen := ""
var _feed: VBoxContainer
var _open := {}                   # task results the owner unfolded
var _lines := -1
var _bare := false                # the page without any mission

func setup(s: Shell) -> void: sh = s; add_theme_stylebox_override("panel", StyleBoxEmpty.new()); hide()

func show_page(id: String) -> void:
	Ui.clear(self); _seen = "?"; _lines = -1; _feed = null; _left = null; show()
	if id == "missions": _missions()
	else: _activity()
	refresh()

func _title(t: String, extra := []) -> Control:
	var h := Ui.row(8, [Ui.title(t), Ui.gap()]); extra.map(h.add_child); return h

# --- missions -------------------------------------------------------------------------------------------------------------------------
func _missions() -> void:
	## Nothing yet: one question in the middle. Later: the list, the chosen mission, and the message box below.
	var none: bool = sh.sim.provider.missions.is_empty(); var box := Composer.new().setup(sh, "Describe what the team should make"); box.slot = "command"; box.sent.connect(func(t): sh.mission(t)); box.chips(); _bare = none; _left = Ui.col(3); _right = Ui.col(16)
	if none:
		var ask := Ui.label("What should the team make?", Ui.TXT, 28, 600); ask.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; var how := Ui.text("They split the work, use their own tools, check each other, and ask you before anything is saved.", Ui.MID, 15); how.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; var tries := HFlowContainer.new(); tries.alignment = FlowContainer.ALIGNMENT_CENTER; tries.add_theme_constant_override("h_separation", 8); tries.add_theme_constant_override("v_separation", 8)
		for t in ["A website for my small shop", "A one-page business plan", "A script that sorts my photos", "Research with sources"]: tries.add_child(Ui.button(t, func(): box.input.text = Lang.say(t); box.input.grab_focus(); box.input.set_caret_column(box.input.text.length())))
		var v := Ui.col(16, [Ui.tall(Ui.gap(1, 1)), ask, how, Ui.gap(1, 4), box, tries]); v.custom_minimum_size.x = 720; v.size_flags_horizontal = SIZE_SHRINK_CENTER
		if not sh.ai.online(): var b := Ui.button("Connect an AI service first", func(): sh.go("settings", "providers"), "solid", "plug"); b.size_flags_horizontal = SIZE_SHRINK_CENTER; v.add_child(Ui.gap(1, 4)); v.add_child(b)
		v.add_child(Ui.tall(Ui.gap(1, 60))); add_child(v); return
	var side := Ui.scroll(_left); side.size_flags_horizontal = SIZE_FILL; side.custom_minimum_size.x = 288; var h := Ui.row(30, [side, Ui.scroll(Ui.pad(_right, 0, 0, 14, 20))]); h.size_flags_vertical = SIZE_EXPAND_FILL; box.custom_minimum_size.x = 760; box.size_flags_horizontal = SIZE_SHRINK_CENTER
	add_child(Ui.pad(Ui.col(20, [_title("Missions", [Ui.button("Open mission folder", func(): OS.shell_show_in_file_manager(ProjectSettings.globalize_path(sh.sim.provider.root), true), "quiet", "folder")]), h, box]), 36, 28, 28, 24))

func _paint_missions() -> void:
	var all: Array = sh.sim.provider.missions.values(); all.reverse(); var key := sel
	if all.is_empty() != _bare: show_page("missions"); return
	for m in all: key += "|%s%s%s%s" % [m.id, m.phase, m.get("note", ""), m.tasks.map(func(t): return "%s%s%d" % [t.state, t.get("note", ""), t.result.length()])]
	if key == _seen or all.is_empty(): return
	_seen = key; Ui.clear(_left); Ui.clear(_right)
	if not sh.sim.provider.missions.has(sel): sel = all[0].id
	for m in all:
		var b := Ui.button("", func(): sel = m.id; refresh(), "quiet"); b.custom_minimum_size.y = 56; var on: bool = m.id == sel; b.size_flags_horizontal = SIZE_EXPAND_FILL
		for k in [["normal", 0.11 if on else 0.0], ["hover", 0.14 if on else 0.06], ["pressed", 0.16]]: b.add_theme_stylebox_override(k[0], Ui.box(Color(1, 1, 1, k[1]), 10, 14))
		var r := Ui.row(11, [_mark(m.phase), Ui.col(1, [Ui.raw(Ui.clip(Ui.label(str(m.goal).replace("\n", " "), Ui.TXT if on else Ui.MID, 14, 500))), Ui.label("%s, %s" % [Shell.PHASE.get(m.phase, m.phase), _day(m.id)], Ui.DIM, 12)])]); r.get_child(1).size_flags_horizontal = SIZE_EXPAND_FILL; r.get_child(1).size_flags_vertical = SIZE_SHRINK_CENTER; r.set_anchors_and_offsets_preset(PRESET_FULL_RECT, PRESET_MODE_MINSIZE, 12); r.mouse_filter = MOUSE_FILTER_IGNORE; b.add_child(r); _left.add_child(b)
	_detail(sh.sim.provider.missions[sel])

func _lift(m: Dictionary) -> void:
	if await sh.cloud.hand_over(m): sh.toast("The cloud has it. You can switch this PC off.")
	else: sh.toast(sh.cloud.trouble, true)
	_seen = ""; refresh()

func _proof(m: Dictionary) -> void:
	## Every test round that really ran on GitHub, with its log.
	var v := Ui.col(9, [Ui.head("Tests on a clean machine")]); var n := 0
	for c in m.cloud.checks:
		n += 1; var good: bool = c.get("report") is Dictionary and c.report.ok; var what: String = ", ".join(c.report.steps.map(func(s): return "%s %s" % [s.name, "passed" if s.ok else "FAILED"])) if c.get("report") is Dictionary else str(c.get("why", "No result")); var r := Ui.row(10, [Ui.glyph("check" if good else "alert", 17, Ui.GOOD if good else Ui.WARN), Ui.text("Round %d: %s" % [n, what], Ui.MID, 13)]); v.add_child(r)
		if c.get("url", "") != "": r.add_child(Ui.button("Log", func(): OS.shell_open(c.url), "quiet", "link_out"))
	var dir := ProjectSettings.globalize_path(sh.sim.provider.root.path_join(m.id).path_join("tests/screenshots")); var pics := Array(DirAccess.get_files_at(dir)).filter(func(f): return f.ends_with(".png")).map(func(f): return dir.path_join(f)) if DirAccess.dir_exists_absolute(dir) else []; if not pics.is_empty(): v.add_child(sh._thumbs(pics.slice(0, 3)))
	if m.cloud.get("pr") is Dictionary and m.cloud.pr.get("url", "") != "": var b := Ui.button("Changes on GitHub, not merged", func(): OS.shell_open(m.cloud.pr.url), "", "link_out"); b.size_flags_horizontal = SIZE_SHRINK_BEGIN; v.add_child(b)
	_right.add_child(Ui.card(v, 14))

func _unfold(id: String) -> void:
	if _open.has(id): _open.erase(id)
	else: _open[id] = 1
	_seen = ""; refresh()

static func _day(id: String) -> String: var d := id.substr(1, 8); return "today" if d == Time.get_date_string_from_system().replace("-", "") else "%s %s" % [int(d.substr(6, 2)), ["", "January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"][clampi(int(d.substr(4, 2)), 0, 12)]]
func _mark(p: String) -> Control: return Ui.glyph({"done": "check", "cancelled": "stop", "paused": "pause", "approval": "alert"}.get(p, "clock"), 18, {"done": Ui.GOOD, "cancelled": Ui.DIM, "paused": Ui.WARN, "approval": Ui.WARN}.get(p, Ui.INFO))

func _detail(m: Dictionary) -> void:
	var lp := sh.sim.provider; _right.add_child(Ui.raw(Ui.text(m.goal, Ui.TXT, 19))); _right.get_child(-1).add_theme_font_override("font", Ui.font(600)); var h := Ui.row(8, [Ui.tag(Shell.PHASE.get(m.phase, m.phase), {"done": Ui.GOOD, "cancelled": Ui.DIM, "approval": Ui.ACT}.get(m.phase, Ui.INFO)), Ui.button("Watch live" if m.phase in ["planning", "briefing", "running", "cloud"] else "Open the recording", func(): sh.watch(m.id), "quiet", "live"), Ui.gap()]); _right.add_child(h); var up: bool = sh.cloud.connected() and m.phase in ["planning", "briefing", "running", "paused"]
	if up: var no := sh.cloud.fits(m); var u := Ui.button("Run in the cloud", _lift.bind(m), "", "cloud", no if no != "" else "Goes on in your cloud, also when this PC is off"); u.disabled = no != ""; h.add_child(u)
	if m.phase == "approval": h.add_child(Ui.button("Do not save", func(): lp.approve(m.id, false))); h.add_child(Ui.button("Save to Documents", func(): lp.approve(m.id, true), "solid", "check"))
	elif m.phase == "cloud": h.add_child(Ui.button("Cloud", func(): sh.go("cloud"), "quiet", "cloud")); h.add_child(Ui.button("Stop", func(): sh.cloud.stop(m.id), "", "stop"))
	elif m.phase == "paused": h.add_child(Ui.button("Discard", func(): lp.cancel(m.id))); h.add_child(Ui.button("Continue", func(): if not lp.resume(m.id): sh.toast("Connect an AI service first.", true), "solid", "play"))
	elif m.phase not in ["done", "cancelled"]: h.add_child(Ui.button("Stop", func(): lp.cancel(m.id), "", "stop"))
	if m.get("exported", "") != "": h.add_child(Ui.button("Show files", func(): OS.shell_show_in_file_manager(m.exported, true), "solid", "folder"))
	if m.get("note", "") != "": _right.add_child(Ui.card(Ui.row(10, [Ui.glyph("alert", 18, Ui.WARN), Ui.text(m.note, Ui.TXT)]), 13))
	if m.has("cloud") and not m.cloud.get("checks", []).is_empty(): _proof(m)
	if m.tasks.is_empty(): _right.add_child(Ui.text("The team is deciding who does what." if m.phase == "planning" else "No plan was made.", Ui.MID))
	var list := Ui.col(13)
	if not m.tasks.is_empty(): var n: int = m.tasks.filter(func(t): return t.state == "done").size(); _right.add_child(Ui.col(9, [Ui.row(8, [Ui.head("Steps"), Ui.gap(), Ui.label("%d of %d" % [n, m.tasks.size()], Ui.DIM, 13)]), Ui.meter(float(n) / m.tasks.size())])); _right.add_child(Ui.card(list, 16))
	for i in m.tasks.size():
		var t: Dictionary = m.tasks[i]; var id := "%s %d" % [m.id, i]; var a: Dictionary = sh.brain.people[t.agent]; var tone: Color = {"done": Ui.GOOD, "active": Ui.INFO, "travel": Ui.INFO, "recovering": Ui.WARN}.get(t.state, Ui.DIM); var words: String = {"done": "Done", "active": "Working", "travel": "Getting ready", "recovering": "Trying again", "waiting": "Next"}.get(t.state, t.state.capitalize())
		var info := Ui.col(2, [Ui.label(t.name, Ui.TXT, 15, 550), Ui.label("%s, %s" % [a.display_name, a.title], Ui.DIM, 13)]); info.size_flags_horizontal = SIZE_EXPAND_FILL; info.size_flags_vertical = SIZE_SHRINK_CENTER; var r := Ui.row(13, [Ui.face(a, 36), info, Ui.dot(tone), Ui.label(words, tone if t.state != "waiting" else Ui.DIM, 13)]); var v := Ui.col(11, [r])
		if t.get("note", "") != "": v.add_child(Ui.text(t.note, Ui.MID, 13))
		if t.result != "":
			r.add_child(Ui.tool("chevron_down" if _open.has(id) else "chevron_right", "Show the result", _unfold.bind(id), 28, 16))
			if _open.has(id): var x := RichTextLabel.new(); Ui.raw(x); x.bbcode_enabled = true; x.fit_content = true; x.selection_enabled = true; x.text = Ui.bb(LiveProvider.plain(t.result).left(9000)); x.add_theme_color_override("default_color", Ui.MID); v.add_child(Ui.rule()); v.add_child(x); if t.get("via", "") != "": v.add_child(Ui.label("Made with " + str(t.via), Ui.DIM, 12))
		if i > 0: list.add_child(Ui.rule())
		list.add_child(v)
	if not m.files.is_empty():
		_right.add_child(Ui.head("Files")); var g := HFlowContainer.new(); g.add_theme_constant_override("h_separation", 8); g.add_theme_constant_override("v_separation", 8); _right.add_child(g)
		for f in m.files: g.add_child(Ui.button("%s   %s" % [f, String.humanize_size(str(m.files[f]).length())], func(): sh.read_file(f, str(m.files[f])), "", "file"))

# --- activity -------------------------------------------------------------------------------------------------------------------------
func _activity() -> void:
	var pick := []
	for f in [["all", "Everything"], ["mission", "Missions"], ["act", "Actions"]] + ([["raw", "Events"]] if sh.prefs.dev else []):
		var b := Ui.button(f[1], func(): filter = f[0]; show_page("activity"), "quiet"); pick.append(b)
		if f[0] == filter: b.add_theme_stylebox_override("normal", Ui.box(Ui.HOVER, 12, Ui.ROUND, Color.TRANSPARENT, 7)); b.add_theme_color_override("font_color", Ui.TXT)
	_feed = Ui.col(8); add_child(Ui.pad(Ui.col(16, [_title("Activity", pick), Ui.scroll(Ui.pad(_feed, 0, 0, 14, 28))]), 36, 28, 28, 0))

func _say(e: Dictionary) -> Array:
	## One recorded event as a sentence: [text, kind, good]. Empty when it is only of technical interest.
	var d: Dictionary = e.data; var t := str(d.get("task", ""))
	match e.type:
		"MissionAssigned": return ["received a mission: %s" % d.get("goal", ""), "mission", true]
		"AgentPlanning": return ["planned %d step%s" % [d.get("tasks", []).size(), "" if d.get("tasks", []).size() == 1 else "s"], "mission", true]
		"ToolUsed" when t == "Checked the files" and not d.get("ok", true): return ["checked the files and repairs: %s" % str(d.get("result", "faults")).left(160), "act", false]
		"ToolUsed": return [t.left(1).to_lower() + t.substr(1) if d.get("ok", true) else "could not finish: " + t.left(1).to_lower() + t.substr(1), "act", d.get("ok", true)]
		"AgentTaskCompleted": return ["finished “%s”" % t, "mission", true] if t != "Direct order" else []
		"AgentRecovering": return ["is repairing “%s”" % t, "mission", false]
		"WaitingForApproval": return ["asked for your approval", "mission", true]
		"ApprovalResolved": return ["received your answer: %s" % ("save it" if d.get("approved") else "do not save"), "mission", true]
		"MissionCompleted": return ["completed the mission", "mission", true]
		"MissionHandedOver": return ["handed the mission to the cloud", "mission", true]
		"MissionCancelled": return ["stopped the mission", "mission", false]
		"MissionFailed": return ["paused the mission: %s" % d.get("why", ""), "mission", false]
	return []

func _paint_feed() -> void:
	var all: Array = sh.history(); if filter == "raw": all = sh.sim.bus.log
	if all.size() == _lines: return
	_lines = all.size(); Ui.clear(_feed); var day := ""; var n := 0; var group: VBoxContainer
	for i in range(all.size() - 1, -1, -1):
		var e: Dictionary = all[i]
		if n > 150: break
		if filter == "raw": n += 1; _feed.add_child(Ui.label("%7.1f  %-22s %-12s %s" % [e.at, e.type, e.agent, str(e.data).left(130)], Ui.MID, 12)); continue
		var s := _say(e)
		if s.is_empty() or (filter != "all" and s[1] != filter) or not sh.brain.people.has(e.agent): continue
		n += 1; var on := str(e.time).left(10)
		if on != day: day = on; _feed.add_child(Ui.pad(Ui.label("Today" if on == Time.get_date_string_from_system() else on, Ui.MID, 13, 600), 4, 10, 0, 0)); group = Ui.col(2); _feed.add_child(Ui.card(group, 12))
		var a: Dictionary = sh.brain.people[e.agent]; var l := Ui.text("%s %s" % [a.display_name, str(s[0]).left(240)], Ui.TXT if s[2] else Ui.MID, 14); l.size_flags_vertical = SIZE_SHRINK_CENTER; var r := Ui.row(13, [Ui.face(a, 28, 0.5), l, Ui.glyph("alert", 16, Ui.TXT) if not s[2] else Ui.gap(1, 1), Ui.label(str(e.time).substr(11, 5), Ui.DIM, 13)]); r.custom_minimum_size.y = 40; group.add_child(r)
	if n == 0: _feed.add_child(Ui.empty("activity", "Nothing here yet", "Everything the agents really do for you is listed here: opened apps, searches, files, missions and approvals. Life in the house is not part of it.", null, 150))

func refresh() -> void:
	if not visible: return
	if _feed: _paint_feed()
	elif _left: _paint_missions()
