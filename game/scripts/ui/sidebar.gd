class_name Sidebar
extends PanelContainer
## Navigation: six places, the eleven agents by portrait, and the connection. Folds to a narrow rail.
const NAV := [["home", "Headquarters"], ["missions", "Missions"], ["live", "Live workspace"], ["cloud", "Cloud"], ["activity", "Activity"], ["agents", "Agents"], ["settings", "Settings"]]
const FULL := 244.0; const RAIL := 64.0
var sh: Shell
var open := true
var team := true
var _nav := {}
var _rows := {}
var _brand: Control
var _fold: Button
var _list: VBoxContainer
var _more: TextureRect
var _count: Label
var _link: Button
var _t := 0.0
var _hold: ScrollContainer
var _fill: Control
var _ai: Label

func setup(s: Shell) -> void:
	sh = s; Glass.on(self, 10, 22.0); var v := Ui.col(2); add_child(v)
	var top := Ui.row(9); top.custom_minimum_size.y = 46; v.add_child(top); var mark := Ui.picture(Ui._svg('<svg xmlns="http://www.w3.org/2000/svg" width="30" height="30" viewBox="0 0 30 30"><path d="M7.5 17a7.5 7.5 0 0 1 15 0" fill="none" stroke="#ffffff" stroke-width="2.4"/><path d="M3 17h24M8 22h14" stroke="#b9bcc2" stroke-width="2" stroke-linecap="round"/></svg>'), 30)
	var own := Shell.own_logo(true)
	if own: own.generate_mipmaps(); mark = Ui.picture(ImageTexture.create_from_image(own), 24); mark.custom_minimum_size = Vector2(24.0 * own.get_width() / own.get_height(), 24)
	_brand = Ui.row(9, [Ui.gap(1, 1), mark, Ui.label("AKATSUKI", Ui.TXT, 15, 650)]); _brand.size_flags_horizontal = SIZE_EXPAND_FILL; top.add_child(_brand); _fold = Ui.tool("sidebar", "Fold the sidebar (Ctrl+B)", toggle, 36); top.add_child(_fold); v.add_child(Ui.gap(1, 6))
	for n in NAV:
		if n[0] == "settings": continue
		var r := _entry(n[0], n[1], 38); v.add_child(r)
		if n[0] == "missions": _count = Ui.label("", Ui.MID, 13, 600); _count.hide(); r.get_child(0).add_child(_count)
		if n[0] == "agents": v.move_child(r, -1); _nav.agents[1].hide(); r.get_child(0).offset_left = 12; _nav.agents[2].add_theme_font_size_override("font_size", 13); _more = Ui.glyph("chevron_down", 15, Ui.DIM); r.get_child(0).add_child(_more); _list = Ui.col(1); _hold = Ui.scroll(_list); v.add_child(_hold); _people()
	_fill = Ui.tall(Ui.gap(1, 1)); v.add_child(_fill); _link = Button.new(); _link.custom_minimum_size.y = 40; _link.pressed.connect(func(): sh.go("settings", "providers")); _link.clip_contents = true; v.add_child(_link); var last := _entry("settings", "Settings", 40); v.add_child(last); _ai = Ui.label("", Ui.DIM, 12); last.get_child(0).add_child(_ai); _fit()

func _entry(id: String, words: String, high: int) -> Button:
	var r := Button.new(); r.custom_minimum_size.y = high; r.pressed.connect(func(): pick(id)); r.mouse_default_cursor_shape = CURSOR_POINTING_HAND; var h := Ui.row(12, [Ui.glyph(id, 19), Ui.clip(Ui.label(words, Ui.MID, 14, 500))]); h.set_anchors_and_offsets_preset(PRESET_FULL_RECT); h.offset_left = 13; h.offset_right = -12; h.mouse_filter = MOUSE_FILTER_IGNORE; r.add_child(h); _nav[id] = [r, h.get_child(0), h.get_child(1)]; return r

func _people() -> void:
	for a in sh.sim.agents:
		var r := Button.new(); r.custom_minimum_size.y = 38; r.mouse_default_cursor_shape = CURSOR_POINTING_HAND; r.pressed.connect(func(): sh.pick_agent.emit(a.slot_name)); r.mouse_entered.connect(func(): sh.peek(a.slot_name, r)); r.mouse_exited.connect(func(): sh.peek("")); _list.add_child(r)
		var f := Ui.face(a.info, 30); var d := Control.new(); d.custom_minimum_size = Vector2(12, 12); d.size_flags_vertical = SIZE_SHRINK_CENTER; d.mouse_filter = MOUSE_FILTER_IGNORE; d.draw.connect(func(): _dot(d, a.slot_name)); var n := Ui.clip(Ui.label(a.info.display_name, Ui.MID, 14)); var h := Ui.row(11, [f, n, Ui.gap(10, 1)]); h.set_anchors_and_offsets_preset(PRESET_FULL_RECT); h.offset_left = 9; h.offset_right = -9; h.mouse_filter = MOUSE_FILTER_IGNORE; r.add_child(h); r.add_child(d); _rows[a.slot_name] = [r, n, d, f]

func _dot(d: Control, slot: String) -> void:
	var s := sh.status(slot)
	if s.kind in ["rest", "live"]: return
	var c := d.size / 2.0
	if s.kind == "work": var p := fmod(_t, 1.8) / 1.8; d.draw_circle(c, 3.0 + 3.0 * p, Color(s.tone, 0.35 * (1.0 - p)), true, -1.0, true)
	d.draw_circle(c, 3.0, Color(s.tone, 1.0 if s.kind != "live" else 0.75), true, -1.0, true)

func pick(id: String) -> void:
	if id == "agents":
		if not open: toggle(); team = true
		else: team = not team
		_fit(); return
	sh.go(id)

func toggle() -> void: open = not open; _fit(); sh.layout(); sh.put("side", open)
func _fit() -> void:
	for k in _nav: _nav[k][2].visible = open; _nav[k][0].tooltip_text = "" if open else NAV.filter(func(n): return n[0] == k)[0][1]
	_brand.visible = open; _fold.tooltip_text = "Fold the sidebar (Ctrl+B)" if open else "Show the sidebar (Ctrl+B)"; _fold.size_flags_horizontal = SIZE_SHRINK_END if open else SIZE_EXPAND | SIZE_SHRINK_CENTER; _more.visible = open; _more.texture = Ui.icon("chevron_down" if team else "chevron_right", 15); _hold.visible = team; _fill.visible = not team; _ai.visible = open; _nav.agents[1].visible = not open; _nav.agents[1].texture = Ui.icon("agents", 19)
	for k in _rows: _rows[k][1].visible = open; _place(_rows[k][2])
	refresh()

func _place(d: Control) -> void:
	## The activity dot stands at the end of the row, or on the corner of the portrait in the rail.
	d.set_anchors_and_offsets_preset(PRESET_CENTER_RIGHT if open else PRESET_CENTER_LEFT, PRESET_MODE_KEEP_SIZE, 0)
	var y := 0.0 if open else 11.0; d.offset_left = -23.0 if open else 29.0; d.offset_right = d.offset_left + 12.0; d.offset_top = y - 6.0; d.offset_bottom = y + 6.0

func refresh() -> void:
	for k in _nav: var on: bool = k == sh.page and (k != "home" or sh.panel.slot == ""); _style(_nav[k][0], on); _nav[k][1].modulate = Ui.TXT if on else Ui.MID; _nav[k][2].add_theme_color_override("font_color", Ui.TXT if on else Ui.MID)
	for k in _rows: var on: bool = k == sh.panel.slot and sh.page == "home"; _style(_rows[k][0], on); _rows[k][1].add_theme_color_override("font_color", Ui.TXT if on else Ui.MID)
	var wait: int = sh.sim.provider.missions.values().filter(func(m): return m.phase in ["planning", "briefing", "running", "approval", "cloud"]).size(); _count.visible = wait > 0 and open; _count.text = str(wait)
	var ok := sh.ai.online(); var n := sh.ai.ready_ids().size(); _ai.text = "%d AI service%s" % [n, "" if n == 1 else "s"] if ok else ""; _link.visible = not ok
	if ok or _link.get_child_count() > 0 and _link.get_meta("open") == open: return
	_link.set_meta("open", open); Ui.clear(_link); _link.tooltip_text = "" if open else "Connect AI"; var h := Ui.row(11, [Ui.glyph("plug", 18, Ui.TXT)]); h.set_anchors_and_offsets_preset(PRESET_FULL_RECT); h.offset_left = 13; h.mouse_filter = MOUSE_FILTER_IGNORE; _link.add_child(h)
	for k in ["normal", "hover", "pressed"]: _link.add_theme_stylebox_override(k, Ui.box(Color(1, 1, 1, 0.2 if k == "hover" else 0.13), 0, Ui.ROUND, Ui.EDGE))
	if open: h.add_child(Ui.clip(Ui.label("Connect AI", Ui.TXT, 14, 600)))

func _style(b: Button, on: bool) -> void:
	if b.has_meta("on") and b.get_meta("on") == on: return
	b.set_meta("on", on); b.add_theme_stylebox_override("normal", Ui.box(Color(1, 1, 1, 0.12) if on else Color.TRANSPARENT, 0, 12)); b.add_theme_stylebox_override("hover", Ui.box(Color(1, 1, 1, 0.15 if on else 0.07), 0, 12)); b.add_theme_stylebox_override("pressed", Ui.box(Color(1, 1, 1, 0.17), 0, 12)); b.add_theme_stylebox_override("focus", Ui.ring(12))

func _process(d: float) -> void:
	_t += d
	for k in _rows: _rows[k][2].queue_redraw()
