class_name AgentPanel
extends PanelContainer
## The conversation with one agent. Opens beside the house, can be minimised to a small bar, widened or closed.
const SLIM := 404.0; const WIDE := 640.0
var sh: Shell
var slot := ""
var wide := false
var small := false
var more := false
var box: Composer
var _state: Label
var _dot: Control
var _tone := Ui.DIM
var _job: Control
var _about: Control
var _list: VBoxContainer
var _roll: ScrollContainer
var _think: Label
var _want_end := 0
var _seen := ""

func setup(s: Shell) -> void:
	sh = s; Glass.on(self, 0, 22.0); hide()

func open(id: String) -> void:
	var fresh := id != slot or small; slot = id; small = false; show()
	if fresh: _build()
func close() -> void: slot = ""; hide()
func minimise() -> void: small = true; _build()
func bar_width() -> float: return 0.0 if slot == "" or small else (WIDE if wide else SLIM)

func _build() -> void:
	Ui.clear(self); var a: Dictionary = sh.brain.people[slot]; _dot = Control.new(); _dot.custom_minimum_size = Vector2(8, 8); _dot.size_flags_vertical = SIZE_SHRINK_CENTER; _dot.draw.connect(func(): _dot.draw_circle(Vector2(4, 4), 3.5, _tone, true, -1.0, true)); _state = Ui.clip(Ui.label("", Ui.MID, 13)); _seen = ""
	if small:
		var b := Button.new(); b.custom_minimum_size = Vector2(230, 56); b.tooltip_text = "Open the conversation"; b.pressed.connect(func(): open(slot)); for k in ["normal", "hover", "pressed"]: b.add_theme_stylebox_override(k, Ui.box(Ui.RAISE if k == "hover" else Color.TRANSPARENT, 0, 22))
		add_child(b); var r := Ui.row(10, [Ui.face(a, 38), Ui.col(0, [Ui.label(a.display_name, Ui.TXT, 14, 600), Ui.row(6, [_dot, _state])]), Ui.tool("close", "Close", sh.leave_agent, 28, 16)]); r.get_child(1).size_flags_horizontal = SIZE_EXPAND_FILL; r.get_child(1).size_flags_vertical = SIZE_SHRINK_CENTER; r.mouse_filter = MOUSE_FILTER_IGNORE; r.get_child(1).mouse_filter = MOUSE_FILTER_IGNORE; var m := Ui.pad(r, 10, 8, 8, 8); m.mouse_filter = MOUSE_FILTER_IGNORE; add_child(m); refresh(); return
	var v := Ui.col(0); add_child(v); var names := Ui.col(1, [Ui.label(a.display_name, Ui.TXT, 16, 600), Ui.row(7, [_dot, _state])]); names.size_flags_horizontal = SIZE_EXPAND_FILL; names.size_flags_vertical = SIZE_SHRINK_CENTER
	var tools := Ui.row(0, [Ui.tool("info", "About %s" % a.display_name, func(): more = not more; _show_about(), 32, 18), Ui.tool("collapse" if wide else "expand", "Narrower" if wide else "Wider", func(): wide = not wide; _build(); sh.layout(), 32, 18), Ui.tool("minimize", "Minimise", func(): minimise(); sh.layout(), 32, 18), Ui.tool("close", "Close (Esc)", sh.leave_agent, 32, 18)]); tools.size_flags_vertical = SIZE_SHRINK_CENTER
	v.add_child(Ui.pad(Ui.row(12, [Ui.face(a, 44, 0.5), names, tools]), 16, 14, 10, 12)); v.add_child(Ui.rule())
	_about = MarginContainer.new(); v.add_child(_about); _job = MarginContainer.new(); v.add_child(_job); _list = Ui.col(20); _roll = Ui.scroll(Ui.pad(_list, 20, 18, 20, 12)); v.add_child(_roll); _roll.get_v_scroll_bar().changed.connect(func(): if _want_end > 0: _roll.scroll_vertical = int(_roll.get_v_scroll_bar().max_value))
	_think = Ui.label("", Ui.MID, 13); _think.hide(); v.add_child(Ui.pad(_think, 20, 0, 20, 10)); box = Composer.new().setup(sh, "Message %s" % a.display_name, true); box.slot = slot; box.sent.connect(func(t): sh.send(t, slot)); v.add_child(Ui.pad(box, 10, 0, 10, 10)); box.chips()
	var talk: Array = sh.brain.memory.of(slot).talk.slice(-40)
	if talk.is_empty(): _hello(a)
	for e in talk: add(e)
	_show_about(); refresh(); box.input.grab_focus.call_deferred()

func _hello(a: Dictionary) -> void:
	var v := Ui.col(8, [Ui.text(Crew.intro(slot), Ui.TXT, 15), Ui.gap(1, 8)]); _list.add_child(v)
	for t in {"command": ["Organise a mission for my team", "What is the team working on?"], "engineering": ["Build a website for my small shop", "Explain how you would design an app"], "knowledge": ["Remember that I prefer short answers", "What do you remember about me?"], "desktop": ["Open YouTube", "What windows are open?"], "research": ["Find the latest on solar panels, with sources", "Compare two ideas for me"], "automation": ["Every day at 9:00, give me a short plan", "Show my workflows"], "creative": ["Design a simple logo as SVG", "Write a video script"], "recovery": ["Is any mission paused?", "What went wrong last time?"], "resources": ["Show today's AI usage", "Which free models are we using?"], "evolution": ["Compare two models on one question", "How could the team work better?"], "oversight": ["Review the last mission", "Is this link safe?"]}[slot]:
		var b := Ui.button(t, func(): sh.send(Lang.say(t), slot)); b.alignment = HORIZONTAL_ALIGNMENT_LEFT; b.size_flags_horizontal = SIZE_SHRINK_BEGIN; b.add_theme_font_override("font", Ui.font()); b.add_theme_color_override("font_color", Ui.MID); v.add_child(b)

func add(e: Dictionary) -> void:
	if small or _list == null: return
	if _list.get_child_count() == 1 and _list.get_child(0).get_child_count() > 2 and sh.brain.memory.of(slot).talk.size() <= 1: Ui.clear(_list)
	_want_end = 12; var t := RichTextLabel.new(); Ui.raw(t); t.bbcode_enabled = true; t.fit_content = true; t.selection_enabled = true; t.context_menu_enabled = true; t.scroll_active = false; t.text = Ui.bb(str(e.text) if e.get("who", "agent") == "you" else Lang.known(str(e.text))); t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; t.size_flags_horizontal = SIZE_EXPAND_FILL; t.meta_clicked.connect(func(m): if str(m).begins_with("https://"): OS.shell_open(str(m)))
	match str(e.get("who", "agent")):
		"you":
			var p := PanelContainer.new(); p.add_theme_stylebox_override("panel", Ui.box(Color(1, 1, 1, 0.12), 15, 18, Color.TRANSPARENT, 9)); p.add_child(t); var w: float = minf(Ui.font().get_string_size(str(e.text), HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x + 34.0, (WIDE if wide else SLIM) - 88.0) if "\n" not in str(e.text) else (WIDE if wide else SLIM) - 88.0; p.custom_minimum_size.x = w; p.size_flags_horizontal = SIZE_SHRINK_END; _list.add_child(p)
		"note":
			var v := Ui.col(10, [Ui.row(10, [_top(Ui.glyph("alert", 18, Ui.TXT)), t])]); _list.add_child(v)
			if e.get("connect", false): v.add_child(Ui.button("Connect an AI service", func(): sh.go("settings", "providers"), "solid", "plug")); v.get_child(-1).size_flags_horizontal = SIZE_SHRINK_BEGIN
		_:
			var v := Ui.col(7); _list.add_child(v); var did: Array = e.get("done", [])
			if not did.is_empty(): v.add_child(_steps(did))
			v.add_child(t); if e.get("mission", "") != "": v.add_child(Ui.row(6, [Ui.button("Watch live", func(): sh.watch(e.mission), "", "live"), Ui.button("Open mission", func(): sh.open_mission(e.mission), "quiet")]))
			if e.get("via", "") != "": t.tooltip_text = str(e.via)
			if sh.prefs.dev and e.get("via", "") != "": v.add_child(Ui.label(str(e.via), Ui.DIM, 12))

static func _top(c: Control) -> Control: c.size_flags_vertical = SIZE_SHRINK_BEGIN; return c
func _steps(did: Array) -> Control:
	var v := Ui.col(3); var l := Ui.col(4); l.hide(); var bad := did.filter(func(d): return not d.ok).size(); var b := Ui.button("%d step%s%s" % [did.size(), "" if did.size() == 1 else "s", ", %d failed" % bad if bad else ""], Callable(), "quiet", "chevron_right"); b.size_flags_horizontal = SIZE_SHRINK_BEGIN; b.add_theme_font_size_override("font_size", 13); b.pressed.connect(func(): l.visible = not l.visible; b.icon = Ui.icon("chevron_down" if l.visible else "chevron_right", 18)); v.add_child(b); v.add_child(Ui.pad(l, 12))
	for d in did: var r := Ui.row(8, [Ui.glyph("check" if d.ok else "alert", 15, Ui.GOOD if d.ok else Ui.WARN), Ui.text(str(d.what), Ui.MID, 13)]); r.tooltip_text = str(d.text); l.add_child(r)
	return v

func _show_about() -> void:
	Ui.clear(_about)
	if not more: return
	var a: Dictionary = sh.brain.people[slot]; var g: Agent = sh.sim.by_slot[slot]; var v := Ui.col(9, [Ui.label(a.title, Ui.TXT, 14, 600), Ui.text(Crew.intro(slot), Ui.MID, 13)]); v.get_child(1).visible = not sh.brain.memory.of(slot).talk.is_empty(); var grid := GridContainer.new(); grid.columns = 2; grid.add_theme_constant_override("h_separation", 14); grid.add_theme_constant_override("v_separation", 7); v.add_child(grid)
	for k in [["energy", "Energy"], ["food", "Food"], ["social", "Social"]]: grid.add_child(Ui.label(k[1], Ui.DIM, 13)); var p := ProgressBar.new(); p.show_percentage = false; p.custom_minimum_size = Vector2(150, 5); p.size_flags_vertical = SIZE_SHRINK_CENTER; p.value = g.needs[k[0]] * 100.0; p.add_theme_stylebox_override("background", Ui.box(Color(1, 1, 1, 0.08), 0, 3)); p.add_theme_stylebox_override("fill", Ui.box(Ui.MID, 0, 3)); grid.add_child(p)
	var plan := sh.ai.plan_for(slot); grid.add_child(Ui.label("Model", Ui.DIM, 13)); grid.add_child(Ui.clip(Ui.label("%s, %s" % [sh.ai.info[plan[0][0]].name, plan[0][1]] if not plan.is_empty() else "Not connected", Ui.MID, 13))); var facts: Array = sh.brain.memory.of(slot).facts
	if not facts.is_empty(): v.add_child(Ui.label("Remembers", Ui.DIM, 13)); v.add_child(Ui.text("\n".join(facts.slice(-6).map(func(f): return "•  " + str(f))), Ui.MID, 13))
	v.add_child(Ui.button("Clear conversation and memory", func(): sh.brain.memory.forget(slot); more = false; _build(), "quiet", "trash")); v.get_child(-1).size_flags_horizontal = SIZE_SHRINK_BEGIN; _about.add_child(Ui.pad(v, 18, 13, 18, 11)); _about.get_child(0).add_child(Control.new())

func refresh() -> void:
	if slot == "" or _state == null: return
	var s := sh.status(slot); _state.text = s.text; _tone = s.tone; _dot.queue_redraw()
	if small: return
	var on: bool = sh.brain.busy.has(slot); _think.visible = on; _think.text = sh.doing.get(slot, "Thinking") + ".".repeat(1 + int(Time.get_ticks_msec() / 400.0) % 3); var m := sh.mission_of(slot); var k := "%s %s" % [m.get("id", ""), m.get("phase", "")]
	if k == _seen: return
	_seen = k; Ui.clear(_job)
	if m.is_empty(): return
	var b := Ui.button("", func(): sh.open_mission(m.id)); b.custom_minimum_size.y = 50; b.size_flags_horizontal = SIZE_EXPAND_FILL; var r := Ui.row(10, [Ui.glyph("missions", 18, Ui.ACT), Ui.col(0, [Ui.clip(Ui.label(m.goal, Ui.TXT, 13, 550)), Ui.label(Shell.PHASE.get(m.phase, m.phase), Ui.DIM, 12)]), Ui.glyph("chevron_right", 16)]); r.get_child(1).size_flags_horizontal = SIZE_EXPAND_FILL; r.get_child(1).size_flags_vertical = SIZE_SHRINK_CENTER; r.set_anchors_and_offsets_preset(PRESET_FULL_RECT, PRESET_MODE_MINSIZE, 10); r.mouse_filter = MOUSE_FILTER_IGNORE; b.add_child(r); _job.add_child(Ui.pad(b, 14, 12, 14, 0))

func _process(_d: float) -> void:
	if _want_end > 0 and _roll and is_instance_valid(_roll): _want_end -= 1; _roll.scroll_vertical = int(_roll.get_v_scroll_bar().max_value)
