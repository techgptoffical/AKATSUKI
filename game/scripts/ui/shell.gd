class_name Shell
extends CanvasLayer
## The interface: sidebar, the house, one conversation at a time, pages, permission cards and short notices.
signal pick_agent(slot: String)
signal view_room(id: String)
signal zoom(by: int)
signal companion(on: bool)
const M := 12.0                   # distance of every panel to the window edge
const PHASE := {"planning": "Planning", "briefing": "Meeting", "running": "Working", "approval": "Waiting for you", "paused": "Paused", "done": "Completed", "cancelled": "Stopped", "cloud": "In the cloud"}
var sim: Simulation
var house: House
var rig: PixelRig
var ai: AiRouter
var brain: Brain
var front: Front
var voice: Voice
var sound: Sound
var world: PixelWorld
var root := Control.new()
var side := Sidebar.new()
var panel := AgentPanel.new()
var pages := Pages.new()
var settings := SettingsPage.new()
var cloud: Cloud
var clouds := CloudPage.new()
var lives := LivePage.new()
var talk := TalkBar.new()
var _veil := ColorRect.new()          # the house behind the pages: blurred, dark and almost without colour
var _haze := 0.0
var _talked := false
var _now: Button                  # who is at work, shown over the house only while somebody is
var _now_key := ""
var _off := 0.0                   # seconds until this PC is switched off, only after the owner asked for it
var _greeted := false
var box: Composer
var page := "home"
var files: Array = []             # attached to the next message or mission
var doing := {}                   # slot -> what the agent is doing for the owner right now
var prefs := {"language": "auto", "dev": false, "side": true, "quality": 2, "time": -1.0, "weather": "clear", "mute": false, "ambient": 0.0, "weather_sound": 0.0, "interface": 0.5, "voice": 0.8, "companion": true, "stay": false, "pace": 1.0}
var prefs_file := ""
var _tools: PanelContainer
var _rooms: PopupMenu
var _peek: PanelContainer
var _peeking := ""
var _asks := []                   # open questions, oldest first
var _ask: PanelContainer
var _note: PanelContainer
var _note_t := 0.0
var _dev: Label
var _dim: ColorRect
var _sheet: PanelContainer
var _tick := 0.0
var _sw := Sidebar.FULL
var _pw := 0.0
var _hist := []
var _hist_n := -1

func setup(w: PixelWorld, s: Simulation, b: Brain, f: Front, v: Voice, a: AiRouter, snd: Sound, file: String, c: Cloud) -> void:
	cloud = c; world = w; sim = s; house = w.house; rig = w.rig; brain = b; front = f; voice = v; ai = a; sound = snd; prefs_file = file
	if FileAccess.file_exists(file):
		var d = JSON.parse_string(FileAccess.get_file_as_string(file))
		if d is Dictionary: for k in prefs: if typeof(d.get(k)) == typeof(prefs[k]) or (prefs[k] is int and d.get(k) is float): prefs[k] = int(d[k]) if prefs[k] is int else d[k]
	Lang.names = sim.agents.map(func(a): return a.info.display_name); Lang.use(prefs.language)
	root.theme = Ui.theme(); root.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS; root.set_anchors_preset(Control.PRESET_FULL_RECT); root.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(root); _veil.material = ShaderMaterial.new(); _veil.material.shader = Glass.shader("veil"); _veil.set_anchors_preset(Control.PRESET_FULL_RECT); _veil.mouse_filter = Control.MOUSE_FILTER_IGNORE; _veil.hide(); root.add_child(_veil); root.add_child(Glass.again()); side.open = prefs.side; _sw = _side_goal()
	box = Composer.new().setup(self, "Ask an agent, or give the team a mission"); box.sent.connect(func(t): send(t)); root.add_child(box); _corner(); panel.setup(self); root.add_child(panel); pages.setup(self); root.add_child(pages); settings.setup(self); settings.hide(); root.add_child(settings); clouds.setup(self, c); root.add_child(clouds); lives.setup(self); root.add_child(lives); c.notice.connect(toast); c.home.connect(_came_home); side.setup(self); root.add_child(side)
	_now = Button.new(); _now.hide(); _now.pressed.connect(func(): go("live")); _now.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND; root.add_child(_now); root.add_child(Glass.again()); talk.setup(self); root.add_child(talk)
	_peek = PanelContainer.new(); Glass.on(_peek, 13, 18.0); _peek.mouse_filter = Control.MOUSE_FILTER_IGNORE; _peek.hide(); root.add_child(_peek); _ask = PanelContainer.new(); _ask.hide(); root.add_child(_ask); _note = PanelContainer.new(); Glass.on(_note, 14, 22.0); _note.mouse_filter = Control.MOUSE_FILTER_IGNORE; _note.hide(); root.add_child(_note)
	_dev = Ui.label("", Ui.MID, 12); _dev.add_theme_stylebox_override("normal", Ui.box(Color(Ui.BG, 0.8), 8, 8, Color.TRANSPARENT, 4)); root.add_child(_dev); _dim = ColorRect.new(); _dim.color = Color(0, 0, 0, 0.42); _dim.set_anchors_preset(Control.PRESET_FULL_RECT); _dim.hide(); _dim.gui_input.connect(func(e): if e is InputEventMouseButton and e.pressed: close_sheet()); root.add_child(_dim); root.add_child(Glass.again()); _sheet = PanelContainer.new(); Glass.on(_sheet, 26, 26.0, "float", {"tint": Color(0.082, 0.086, 0.094, 0.74)}); _sheet.hide(); root.add_child(_sheet)
	brain.said.connect(func(slot, e): if slot == panel.slot: panel.add(e)); brain.state.connect(_state); brain.permit.connect(_permit); brain.model_line.connect(toast); front.toast.connect(toast); front.focus.connect(func(slot): if slot != "": pick_agent.emit(slot)); voice.trouble.connect(func(t): toast(t, true)); voice.note.connect(func(t): toast(t)); voice.changed.connect(_voice_sound); ai.notice.connect(toast); ai.changed.connect(func(): settings.stale = true; side.refresh()); sim.provider.line.connect(toast); sim.bus.event.connect(_event)
	get_viewport().size_changed.connect(layout)
	for m in sim.provider.missions.values(): if m.phase == "approval": _approval(m)
	apply(); layout()

# --- settings kept between runs -------------------------------------------------------------------------------------------------------
func put(k: String, v) -> void:
	prefs[k] = v; apply(); var f := FileAccess.open(prefs_file, FileAccess.WRITE)
	if f: f.store_string(JSON.stringify(prefs))
func apply() -> void:
	sound.mute = prefs.mute; sound.level = {"ambient": prefs.ambient, "weather": prefs.weather_sound, "interface": prefs.interface, "voice": prefs.voice}; voice.volume = 0.0 if prefs.mute else prefs.voice; world.quality(prefs.quality); world.sky.mode = "auto" if prefs.time < 0.0 else "fixed"; world.sky.weather = prefs.weather; sim.speed = prefs.pace; _dev.visible = prefs.dev
	if prefs.time >= 0.0: world.sky.hour = prefs.time

# --- what everyone is doing -----------------------------------------------------------------------------------------------------------
func mission_of(slot: String) -> Dictionary:
	for m in sim.provider.missions.values():
		if m.phase in ["planning", "briefing", "running", "approval"] and (slot in m.team or m.get("lead", "") == slot): return m
	return {}
func status(slot: String) -> Dictionary:
	## {text, tone, kind}: kind is work (for the owner), ask (waiting for an answer), live (up and about) or rest.
	for q in _asks: if q.slot == slot: return {"text": "Waiting for your answer", "tone": Ui.WARN, "kind": "ask"}
	var d: Dictionary = sim.by_slot[slot].duty
	if d.get("do", "") == "approve": return {"text": d.label, "tone": Ui.WARN, "kind": "ask"}
	if d.get("do", "") in ["queue", "stand"]: return {"text": d.label, "tone": Ui.MID, "kind": "wait"}
	if doing.has(slot): return {"text": doing[slot], "tone": Ui.ACT, "kind": "work"}
	var a: Agent = sim.by_slot[slot]; var l := a.label if a.label != "" else a.state
	if a.mode == "mission": return {"text": l, "tone": Ui.ACT, "kind": "work"}
	return {"text": l, "tone": Ui.DIM, "kind": "rest"} if a.state in ["Sleeping", "Idle"] else {"text": l, "tone": Ui.GOOD, "kind": "live"}

func history() -> Array:
	## The saved record of real work, kept in memory after the first read.
	var p := sim.provider.root.path_join("history.jsonl")
	if _hist_n < 0 and FileAccess.file_exists(p):
		_hist.clear()                             # the file already holds what happened since the start
		for l in FileAccess.get_file_as_string(p).strip_edges().split("\n").slice(-600): var e = JSON.parse_string(l); if e is Dictionary and e.has_all(["time", "type", "agent", "data"]): _hist.append(e)
	_hist_n = 1; return _hist

# --- getting around -------------------------------------------------------------------------------------------------------------------
func go(id: String, tab := "") -> void:
	var fresh := id != page; page = id; pages.hide(); settings.hide(); clouds.hide(); lives.hide()
	match id:
		"missions", "activity": pages.show_page(id)
		"settings": settings.open(tab)
		"cloud": clouds.open()
		"live": lives.open()
	for p in [pages, settings, clouds, lives]: if p.visible and fresh: Ui.arrive(p)
	side.refresh(); layout()
func open_mission(id: String) -> void: pages.sel = id; go("missions")
static func own_logo(wide := false) -> Image:
	## The owner's own logo from the characters folder. Without it the app keeps its neutral mark.
	var p := Simulation.cast_dir().path_join("logo_wide.png" if wide else "logo.png"); return Image.load_from_file(p) if FileAccess.file_exists(p) else null
func watch(id: String) -> void: lives.sel = id; go("live")
func show_agent(slot: String) -> void:
	if slot == "": panel.close()
	else: page = "home"; pages.hide(); settings.hide(); clouds.hide(); lives.hide(); panel.open(slot)
	side.refresh(); layout()
func leave_agent() -> void: pick_agent.emit("")
func full(on: bool) -> void:
	## The house alone on the whole screen.
	root.visible = not on; DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if on else DisplayServer.WINDOW_MODE_MAXIMIZED); layout()

func _corner() -> void:
	_tools = PanelContainer.new(); Glass.on(_tools, 5, 24.0); root.add_child(_tools); var h := Ui.row(0); _tools.add_child(h); _rooms = PopupMenu.new(); _tools.add_child(_rooms); var ids := ["house"] + Array(house.rooms.keys()).filter(func(k): return k != "stairs")
	for k in ids: _rooms.add_item("Whole house" if k == "house" else house.rooms[k].name)
	_rooms.index_pressed.connect(func(i): view_room.emit(ids[i])); var b := Ui.tool("pin", "Go to a room", Callable()); b.pressed.connect(func(): _rooms.reset_size(); var p := b.get_screen_position() + Vector2(b.size.x - _rooms.size.x, b.size.y + 8) * root.get_viewport_transform().get_scale(); _rooms.position = Vector2i(p); _rooms.popup())
	for t in [b, Ui.tool("minus", "Zoom out", func(): zoom.emit(-1)), Ui.tool("plus", "Zoom in", func(): zoom.emit(1)), Ui.tool("home", "Whole house (Home)", func(): view_room.emit("house")), Ui.tool("fullscreen", "House only, full screen (F11)", func(): full(true))]: h.add_child(t)

func _side_goal() -> float: return M + (Sidebar.FULL if side.open else Sidebar.RAIL)
func layout() -> void:
	if box == null: return
	var z := root.get_viewport_rect().size; side.position = Vector2(M, M); side.size = Vector2(_sw - M, z.y - M * 2.0); var home := page == "home"; var x := _sw
	var pw := minf(z.x - x, 1300.0); for p in [pages, settings, clouds, lives]: p.position = Vector2(x + (z.x - x - pw) / 2.0, 0); p.size = Vector2(pw, z.y)
	_tools.visible = home; _tools.reset_size(); _tools.position = Vector2(z.x - _tools.size.x - M - _pw, M); box.visible = home and (panel.slot == "" or panel.small) and not talk.visible; var w := minf(720.0, z.x - x - _pw - 48.0); box.size = Vector2(w, 0); box.position = Vector2(x + (z.x - x - _pw - w) / 2.0, z.y - box.size.y - 20); panel.visible = panel.slot != "" and home; var mid := x + (z.x - x - _pw) / 2.0
	if _now.visible: _now.size = Vector2.ZERO; _now.position = Vector2(mid - _now.size.x / 2.0, M)
	var tw := minf(620.0, z.x - x - (_pw if home else 0.0) - 40.0); talk.size = Vector2(tw, 0); talk.position = Vector2((mid if home else x + (z.x - x) / 2.0) - tw / 2.0, z.y - talk.size.y - (20.0 if home or page in ["settings", "activity", "live"] else 92.0))
	if panel.small: panel.reset_size(); panel.position = Vector2(z.x - panel.size.x - M, z.y - panel.size.y - 20)
	else: panel.size = Vector2(maxf(panel.bar_width(), 60.0), z.y - M * 2.0); panel.position = Vector2(z.x - _pw, M)
	_ask.visible = not _asks.is_empty() and not (_asks[0].has("mission") and (page in ["missions", "cloud"] or (page == "live" and lives.sel == _asks[0].mission)))          # those pages have their own buttons
	if _ask.visible: _ask.size = Vector2(430, 0); _ask.position = Vector2(x + (z.x - x - _pw - _ask.size.x) / 2.0, 22)
	if _note.visible: _note.reset_size(); _note.position = Vector2(x + (z.x - x - _pw - _note.size.x) / 2.0, z.y - _note.size.y - ((z.y - talk.position.y + 12.0) if talk.visible else (z.y - box.position.y + 14.0) if box.visible else (112.0 if page in ["missions", "cloud"] else 34.0)))
	if _sheet.visible: _sheet.reset_size(); _sheet.position = ((z - _sheet.size) / 2.0).max(Vector2(20, 20))
	_dev.reset_size(); _dev.position = Vector2(x + 14, 14)
	if root.is_layout_rtl(): for c in [side, pages, settings, clouds, lives, _tools, box, _now, talk, panel, _ask, _note, _dev]: _turn(c)          # Arabic, Persian and Urdu: everything from right to left

func _turn(c: Control) -> void: c.position.x = root.get_viewport_rect().size.x - c.position.x - c.size.x

func free_area() -> Rect2:
	## The part of the window where the house is seen. The camera centres its subject here.
	var z := root.get_viewport_rect().size
	return Rect2(_pw if root.is_layout_rtl() else _sw, 0, z.x - _sw - _pw, z.y) if root.visible else Rect2(Vector2.ZERO, z)
func bottom() -> float: return 84.0 if root.visible and (box.visible or talk.visible) else 0.0

# --- sending --------------------------------------------------------------------------------------------------------------------------
func send(text: String, slot := "") -> void: var f := files; files = []; chips(); front.take(text, slot, false, f)
func mission(text: String) -> void:
	sim.provider.attach = files; files = []; chips(); var id := sim.provider.start(text)
	if id == "": toast("Connect an AI service first. A free one takes one click.", true); go("settings", "providers")
	else: pages.sel = id; pages.refresh()
func chips() -> void: for c in root.find_children("*", "Composer", true, false): c.chips()
func pick_files() -> void: DisplayServer.file_dialog_show(Lang.say("Attach files"), OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS), "", false, DisplayServer.FILE_DIALOG_MODE_OPEN_FILES, PackedStringArray(["*.txt,*.md,*.csv,*.json,*.html,*.css,*.js,*.py,*.pdf,*.docx,*.png,*.jpg,*.jpeg,*.webp;Documents, code and images"]), func(ok, paths, _i): if ok: dropped(paths))

func dropped(paths: PackedStringArray) -> void:
	## Attached files are read here, by the owner's own choice, and sent only with the message they were attached to.
	for f in paths.slice(0, 6):
		var n := f.get_file(); var ext := f.get_extension().to_lower(); var h := FileAccess.open(f, FileAccess.READ)
		if h == null: toast("Could not read %s." % n, true); continue
		var size := h.get_length()
		if ext in ["png", "jpg", "jpeg", "webp"]:
			if size > 4_000_000: toast("%s is over 4 MB." % n, true); continue
			files.append({"name": n, "image": "data:image/%s;base64,%s" % ["jpeg" if ext == "jpg" else ext, Marshalls.raw_to_base64(h.get_buffer(size))]})
		elif ext in ["pdf", "docx"]:
			var r := await brain.desk.ask("read", {"path": f, "owner": true}, 120.0)
			if r.ok: files.append({"name": n, "text": str(r.text)})
			else: toast("%s: %s" % [n, r.text], true)
		else:
			var raw := h.get_buffer(mini(size, 400_001))
			if size > 400_000 or raw.has(0): toast("%s cannot be read. Use a document, text, code or image file." % n, true); continue
			files.append({"name": n, "text": raw.get_string_from_utf8()})
	chips()

# --- things that ask for attention ----------------------------------------------------------------------------------------------------
func _state(slot: String, what: String) -> void:
	if what == "": doing.erase(slot)
	else: doing[slot] = what
func _voice_sound() -> void:
	if voice.mode == "listening": sound.play("listen")
	elif voice.mode == "thinking": sound.play("heard")

func _event(e: Dictionary) -> void:
	if e.type not in ["AgentCalled"]: _hist.append({"time": Time.get_datetime_string_from_system(), "type": e.type, "agent": e.agent, "data": e.data, "mission": e.mission})
	match e.type:
		"WaitingForApproval": _approval(sim.provider.missions[e.mission])
		"MissionCompleted": toast("Mission complete.", false)
		"MissionCancelled", "ApprovalResolved": _drop(e.mission)

func _approval(m: Dictionary) -> void:
	var n: int = m.files.size(); _asks.append({"id": m.id, "slot": "oversight" if "oversight" in m.team else "command", "title": "The work is finished. Save it?", "detail": "%s\n%s to %s" % [m.goal.left(120), "%d file%s and the team notes" % [n, "" if n == 1 else "s"] if n else "The team notes", _short(sim.provider.target(m))], "danger": false, "mission": m.id}); _show_ask()
static func _short(p: String) -> String: var l := p.replace("\\", "/").split("/", false); return " › ".join(l.slice(maxi(0, l.size() - 3)))
func _permit(q: Dictionary) -> void:
	if q.get("closed", false): _drop(q.id); return
	_asks.append(q); sound.play("ask"); _show_ask()
	if voice.chatty or voice.cfg.replies == "always": voice.say(brain.people[q.slot], q.title, false)          # asked aloud, but answered only by a press
	if not get_window().has_focus() and not prefs.companion: get_window().request_attention()
func _drop(id) -> void: _asks = _asks.filter(func(q): return str(q.id) != str(id)); _show_ask()
func answer(yes: bool, all := false) -> void:
	if _asks.is_empty(): return
	var q: Dictionary = _asks.pop_front()
	if q.has("mission"): sim.provider.approve(q.mission, yes)
	else: brain.answer(q.id, yes, all)
	if yes and all: toast("Full access is on. You can change it in Settings, Permissions.")
	_show_ask()
func question() -> Dictionary: return _asks[0] if not _asks.is_empty() else {}

func _show_ask() -> void:
	Ui.clear(_ask); _ask.visible = not _asks.is_empty()
	if _asks.is_empty(): return
	var q: Dictionary = _asks[0]; var a: Dictionary = brain.people[q.slot]; Glass.on(_ask, 20, 24.0, "float", {"rim": 2.2 if q.danger else 1.0, "tint": Color(0.082, 0.086, 0.094, 0.7)}); var t := Ui.text(q.title, Ui.TXT, 15); t.add_theme_font_override("font", Ui.font(600)); var d := Ui.text(str(q.detail).left(400), Ui.MID, 13); d.visible = str(q.detail) != ""; var v := Ui.col(5, [t, d]); v.size_flags_horizontal = Control.SIZE_EXPAND_FILL; var f := Ui.face(a, 42); f.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var h := Ui.row(8, [Ui.gap()]); if q.has("mission"): h.add_child(Ui.button("Look first", func(): open_mission(q.mission), "quiet"))
	if q.get("all", false): h.add_child(Ui.button("Allow everything", func(): answer(true, true), "", "", "Full access: normal work is not asked about again"))
	h.add_child(Ui.button("Do not save" if q.has("mission") else q.get("words", ["Do not allow", "Allow"])[0], func(): answer(false))); h.add_child(Ui.button("Save" if q.has("mission") else q.get("words", ["Do not allow", "Allow"])[1], func(): answer(true), "solid")); _ask.add_child(Ui.col(14, [Ui.row(14, [f, v]), h])); layout.call_deferred()

func _who_works() -> void:
	var on := sim.agents.filter(func(a): return status(a.slot_name).kind == "work"); var key := "" if on.is_empty() or page != "home" or _ask.visible else str(on.map(func(a): return a.slot_name + status(a.slot_name).text))
	if key == _now_key: return
	_now_key = key; _now.visible = key != ""; Ui.clear(_now)
	if key == "": return
	var h := Ui.row(-7); for a in on.slice(0, 5): h.add_child(Ui.face(a.info, 26, 0.5))
	var line := Ui.row(10, [h, Ui.label("%s: %s" % [on[0].info.display_name, str(status(on[0].slot_name).text).left(46)] if on.size() == 1 else "%d agents are working" % on.size(), Ui.TXT, 13, 550), Ui.glyph("live", 17)]); var p := PanelContainer.new(); Glass.on(p, 8, 24.0); p.add_child(Ui.pad(line, 4, 0, 6, 0)); p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for c in p.find_children("*", "Control", true, false): c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for k in ["normal", "hover", "pressed"]: _now.add_theme_stylebox_override(k, StyleBoxEmpty.new())
	_now.tooltip_text = "Watch the work"; _now.add_child(p); _now.custom_minimum_size = p.get_combined_minimum_size(); layout.call_deferred()

func toast(text: String, bad := false) -> void:
	Ui.clear(_note); var l := Ui.label(text.left(180), Ui.TXT, 14)
	if text.length() > 90: l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; l.custom_minimum_size.x = 520
	_note.add_child(Ui.row(10, [Ui.glyph("alert" if bad else "info", 18, Ui.WARN if bad else Ui.INFO), l])); _note.show(); _note.modulate.a = 1.0; _note_t = 3.2 + text.length() * 0.035; layout.call_deferred()

func peek(slot: String, from: Control = null, at := Vector2.ZERO) -> void:
	## The small preview shown over an agent in the sidebar or in the house.
	if slot == "" or (from and slot == panel.slot and not panel.small and page == "home"): _peek.hide(); _peeking = ""; return
	if _peeking != slot:
		_peeking = slot; Ui.clear(_peek); var a: Dictionary = brain.people[slot]; var s := status(slot); var m := mission_of(slot); var v := Ui.col(2, [Ui.label(a.display_name, Ui.TXT, 15, 600), Ui.row(7, [Ui.dot(s.tone), Ui.label(str(s.text).left(44), Ui.MID, 13)])]); v.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		if from: v.add_child(Ui.label(a.title, Ui.DIM, 13))
		if not m.is_empty(): v.add_child(Ui.label("Mission: " + str(m.goal).left(40), Ui.DIM, 13))
		_peek.add_child(Ui.row(12, [Ui.face(a, 48 if from else 38, 0.28), v]))
	_peek.show(); _peek.reset_size(); var z := root.get_viewport_rect().size; _peek.position = (Vector2(_sw + 8, clampf(from.global_position.y - 14, 8, z.y - _peek.size.y - 8)) if from else (at + Vector2(16, 18)).clamp(Vector2(_sw + 8, 8), z - _peek.size - Vector2(8, 8))).round()
	if root.is_layout_rtl() and from: _turn(_peek)

func _came_home(news: Array) -> void:
	## Work returned from the cloud. The first time after a start it is a full report, later a short notice.
	var d: Dictionary = cloud.cfg.last; brain.said.emit("command", brain.memory.said("command", "agent", "%s %s" % [Lang.say(d.say), " ".join(d.items.map(func(i): return "“%s”: %s" % [str(i.goal).left(70), Lang.say(i.tests)]))]))
	if _greeted or _sheet.visible: toast(d.say, news.any(func(c): return c.phase == "paused"))
	else: briefing(d)
	_greeted = true; if voice.cfg.replies == "always": voice.say(brain.people.command, d.say, false)
func briefing(d: Dictionary) -> void:
	## What happened while the PC was off, told by the command agent. Facts only.
	if d.get("items", []).is_empty(): toast("There is no report yet. It comes when a cloud mission ends."); return
	var v := Ui.col(14); var a: Dictionary = brain.people.command; var top := Ui.row(14, [Ui.face(a, 52), Ui.wide(Ui.col(2, [Ui.label("Report from %s" % a.display_name, Ui.TXT, 18, 600), Ui.text(d.say, Ui.MID)])), Ui.tool("speaker", "Read aloud", func(): voice.say(a, d.say + " " + " ".join(d.items.map(func(i): return str(i.goal).left(80) + ". " + i.tests)), false)), Ui.tool("close", "Close", close_sheet)])
	for i in d.items:
		var done: bool = i.phase == "done"; var c := Ui.col(7, [Ui.row(10, [Ui.glyph("check" if done else "pause", 18, Ui.GOOD if done else Ui.WARN), Ui.raw(Ui.text(str(i.goal).replace("\n", " ").left(160), Ui.TXT, 15))])]); v.add_child(Ui.card(c, 14))
		if i.note != "": c.add_child(Ui.text(i.note, Ui.WARN, 13))
		c.add_child(Ui.text(i.tests, Ui.GOOD if i.good else Ui.WARN, 13)); if not i.steps.is_empty(): c.add_child(Ui.text("Done: " + "; ".join(i.steps), Ui.MID, 13))
		if not i.open.is_empty(): c.add_child(Ui.text("Not done: " + "; ".join(i.open), Ui.WARN, 13))
		if not i.files.is_empty(): c.add_child(Ui.text("Files: " + ", ".join(i.files.slice(0, 14)) + (" and %d more" % (i.files.size() - 14) if i.files.size() > 14 else ""), Ui.MID, 13))
		var pics := i.shots.filter(func(p): return FileAccess.file_exists(p)).slice(0, 3) as Array; if not pics.is_empty(): c.add_child(_thumbs(pics))
		var h := Ui.row(8, [Ui.label("%d AI answers, %d test minutes" % [int(i.answers), int(i.minutes)], Ui.DIM, 12), Ui.gap()]); c.add_child(h)
		for l in [["run", "Test log"], ["pr", "Changes on GitHub"]]: if i[l[0]] != "": h.add_child(Ui.button(l[1], func(): OS.shell_open(i[l[0]]), "quiet", "link_out"))
		h.add_child(Ui.button("Open mission", func(): close_sheet(); open_mission(i.id), "", "chevron_right"))
	if not d.todo.is_empty(): v.add_child(Ui.card(Ui.col(6, [Ui.label("Your decision", Ui.TXT, 14, 600)] + d.todo.map(func(t): return Ui.text(t, Ui.MID, 13))), 14))
	v.add_child(Ui.text("Used so far. %s. Spent: 0." % "; ".join(d.used), Ui.DIM, 12)); var s := Ui.scroll(Ui.pad(v, 0, 0, 12)); s.custom_minimum_size.y = minf(root.get_viewport_rect().size.y - 230.0, 200.0 + 190.0 * d.items.size()); sheet(Ui.col(16, [top, s]), 760)
func _thumbs(paths: Array, high := 110.0) -> Control:
	var h := Ui.row(8)
	for p in paths:
		var im := Image.load_from_file(p); if im == null or im.is_empty(): continue
		var b := TextureButton.new(); im.resize(maxi(1, int(im.get_width() * high * 2.0 / im.get_height())), int(high * 2.0), Image.INTERPOLATE_LANCZOS); b.texture_normal = ImageTexture.create_from_image(im); b.ignore_texture_size = true; b.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED; b.custom_minimum_size = Vector2(minf(im.get_width() * 0.5, high * 2.1), high); b.tooltip_text = "Open " + p.get_file(); b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND; b.pressed.connect(func(): OS.shell_open(p)); h.add_child(b)
	return h

func shut_down(n: int) -> void:
	## Reached only from the owner's own press on Hand over and shut down, after the cloud showed every mission back.
	_off = 60.0; var l := Ui.text("", Ui.MID); l.name = "Count"; sheet(Ui.col(16, [Ui.label("%d mission%s safe in the cloud" % [n, " is" if n == 1 else "s are"], Ui.TXT, 18, 600), l, Ui.row(8, [Ui.gap(), Ui.button("Keep this PC on", func(): _off = 0.0; close_sheet()), Ui.button("Shut down now", func(): _off = 0.01, "solid", "moon")])]), 520)
func _countdown(d: float) -> void:
	if not _sheet.visible: _off = 0.0; return                 # closed in any way: the PC stays on
	_off -= d; var l := _sheet.find_child("Count", true, false) as Label; if l: l.text = "This PC switches off in %d seconds. Programs with unsaved work can still stop it." % ceili(maxf(_off, 0.0))
	if _off > 0.0: return
	_off = 0.0; close_sheet(); if cloud.testing: toast("Test: the PC would switch off now."); return
	OS.create_process("shutdown", ["/s", "/t", "0"])          # without /f, so nothing unsaved is lost

func sheet(c: Control, w := 520.0) -> void:
	Ui.clear(_sheet); c.custom_minimum_size.x = w; _sheet.add_child(c); _dim.show()
	if not _sheet.visible: Ui.arrive(_sheet, 0.16); Ui.arrive(_dim, 0.16)
	_sheet.show(); _sheet.reset_size(); layout(); layout.call_deferred()
func close_sheet() -> void: _dim.hide(); _sheet.hide()
func read_file(name_: String, text: String) -> void:
	var t := TextEdit.new(); t.text = text.left(200000); t.editable = false; t.custom_minimum_size = Vector2(860, 560); t.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY; t.add_theme_stylebox_override("read_only", Ui.box(Ui.WELL, 16, 14)); t.add_theme_color_override("font_readonly_color", Ui.TXT); var mono := SystemFont.new(); mono.font_names = PackedStringArray(["Cascadia Mono", "Consolas"]); t.add_theme_font_override("font", mono); t.add_theme_font_size_override("font_size", 13)
	sheet(Ui.col(14, [Ui.row(8, [Ui.label(name_, Ui.TXT, 17, 600), Ui.gap(), Ui.tool("close", "Close", close_sheet)]), t]), 860)

func _process(d: float) -> void:
	if sim == null: return
	if _off > 0.0: _countdown(d)
	var haze := 0.0 if page == "home" else 1.0
	if _haze != haze: _haze = move_toward(_haze, haze, d * 5.0); _veil.visible = _haze > 0.0; _veil.material.set_shader_parameter("on", smoothstep(0.0, 1.0, _haze))
	var g := _side_goal(); var p := panel.bar_width() + M if panel.bar_width() > 0.0 and page == "home" else 0.0; var e := 1.0 - exp(-minf(d, 0.05) * 16.0); var moved := false
	if absf(_sw - g) > 0.1: _sw = lerpf(_sw, g, e) if absf(_sw - g) > 0.6 else g; moved = true
	if absf(_pw - p) > 0.1: _pw = lerpf(_pw, p, e) if absf(_pw - p) > 0.6 else p; moved = true
	var had := _talked; _talked = talk.visible
	if moved or had != _talked or _sheet.visible or _ask.visible or talk.visible or box.size.y != box.get_combined_minimum_size().y: layout()
	if _note.visible: _note_t -= d; _note.modulate.a = clampf(_note_t * 3.0, 0.0, 1.0); if _note_t <= 0.0: _note.hide()
	_tick -= d
	if _tick > 0.0: return
	_tick = 0.35; side.refresh(); panel.refresh(); pages.refresh(); settings.refresh(); clouds.refresh(); lives.refresh(); _who_works()
	if prefs.dev: _dev.text = "%d fps   %d MB video memory   %d events" % [Engine.get_frames_per_second(), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576, sim.bus.log.size()]

func _input(e: InputEvent) -> void:
	if not (e is InputEventKey and e.pressed and not e.echo): return
	match e.keycode:
		KEY_ESCAPE:                                        # one step back at a time
			if not root.visible: full(false)
			elif _sheet.visible: close_sheet()
			elif voice.mode != "off": voice.cancel()
			elif page != "home": go("home")
			elif panel.slot != "": leave_agent()
			else: view_room.emit("house")
		KEY_F11: full(root.visible)
		KEY_B: if e.ctrl_pressed: side.toggle()
		KEY_SPACE: if e.ctrl_pressed: voice.listen(panel.slot if panel.visible else "")
		KEY_K: if e.ctrl_pressed: go("home"); (panel.box if panel.slot != "" and not panel.small else box).input.grab_focus()
		KEY_PERIOD: if e.ctrl_pressed: front.stop()
	if e.keycode in [KEY_ESCAPE, KEY_F11] or (e.ctrl_pressed and e.keycode in [KEY_B, KEY_SPACE, KEY_K, KEY_PERIOD]): get_viewport().set_input_as_handled()
