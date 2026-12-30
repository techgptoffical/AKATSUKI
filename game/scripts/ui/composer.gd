class_name Composer
extends PanelContainer
## The message box: a plus for files, the words, and one round button that talks, sends or stops.
signal sent(text: String)
var sh: Shell
var slot := ""                    # who receives it; "" = the sentence decides
var input := TextEdit.new()
var _go: Button
var _shown := "?"
var _chips := HFlowContainer.new()

func setup(s: Shell, hint: String, bare := false) -> Composer:
	## bare: inside a glass panel, where it is a quiet well instead of glass of its own.
	sh = s; if bare: add_theme_stylebox_override("panel", Ui.box(Color(1, 1, 1, 0.075), 6, 26, Ui.LINE))
	else: Glass.on(self, 7, 29.0, "float", {"tint": Color(0.085, 0.09, 0.098, 0.62)})
	mouse_default_cursor_shape = CURSOR_IBEAM; gui_input.connect(func(e): if e is InputEventMouseButton and e.pressed: input.grab_focus.call_deferred())
	var v := Ui.col(4); v.mouse_filter = MOUSE_FILTER_IGNORE; add_child(v); _chips.hide(); v.add_child(Ui.pad(_chips, 4, 4, 4, 0)); var h := Ui.row(4); h.mouse_filter = MOUSE_FILTER_IGNORE; v.add_child(h); _chips.get_parent().hide()
	h.add_child(_low(Ui.tool("plus", "Attach a file", sh.pick_files, 40))); input.placeholder_text = hint; input.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY; input.scroll_fit_content_height = true; input.context_menu_enabled = true
	for k in ["normal", "focus", "read_only"]: input.add_theme_stylebox_override(k, Ui.box(Color.TRANSPARENT, 4, 0, Color.TRANSPARENT, 0))
	for k in [["font_color", Ui.TXT], ["font_placeholder_color", Ui.DIM], ["caret_color", Ui.TXT], ["background_color", Color.TRANSPARENT]]: input.add_theme_color_override(k[0], k[1])
	input.add_theme_font_size_override("font_size", 15); input.size_flags_horizontal = SIZE_EXPAND_FILL; input.size_flags_vertical = SIZE_SHRINK_CENTER; input.gui_input.connect(_typed); input.text_changed.connect(_fit); h.add_child(input)
	_go = _low(Ui.orb("wave", "Talk (Ctrl+Space)", _press, 40)); h.add_child(_go); _paint(); return self
static func _low(b: Button) -> Button: b.size_flags_vertical = SIZE_SHRINK_END; return b

func _typed(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and e.keycode in [KEY_ENTER, KEY_KP_ENTER] and not e.shift_pressed: accept_event(); _send()

func _fit() -> void:
	input.custom_minimum_size.y = 0.0; var many := input.get_line_count() > 1 or input.get_line_wrap_count(0) > 0; input.scroll_fit_content_height = input.get_total_visible_line_count() < 7
	if not input.scroll_fit_content_height: input.custom_minimum_size.y = 150.0
	if not many: input.custom_minimum_size.y = 0.0

func _busy() -> bool: return sh.brain.busy.has(slot) or (slot == "" and sh.voice.mode in ["thinking", "speaking"])
func _empty() -> bool: return input.text.strip_edges() == "" and sh.files.is_empty()
func _press() -> void:
	## The round button: talk when the box is empty, send when it is not, stop while the agent works.
	if _empty() and not _busy() and sh.voice.mode == "off": sh.voice.listen(slot)
	else: _send()
func _send() -> void:
	var t := input.text.strip_edges()
	if _empty():
		if sh.voice.mode == "listening": sh.voice.finish()
		elif sh.voice.mode != "off": sh.voice.cancel()
		elif _busy(): sh.brain.stop(slot)
		return
	input.clear(); _fit(); sent.emit(t)

func chips() -> void:
	Ui.clear(_chips); _chips.visible = not sh.files.is_empty(); _chips.get_parent().visible = _chips.visible
	for f in sh.files:
		var c := Ui.row(4, [Ui.glyph("image" if f.has("image") else "file", 16), Ui.label(str(f.name).left(34), Ui.MID, 13), Ui.tool("close", "Remove", func(): sh.files.erase(f); sh.chips(), 22, 14)]); var p := PanelContainer.new(); p.add_theme_stylebox_override("panel", Ui.box(Ui.RAISE, 10, 12, Color.TRANSPARENT, 3)); p.add_child(c); _chips.add_child(p)

func _paint() -> void:
	var m: String = sh.voice.mode; var ic := "send"; var tip := "Send (Enter)"
	if _empty():
		if m == "listening": ic = "check"; tip = "Done speaking"
		elif _busy() or m != "off": ic = "stop"; tip = "Stop"
		else: ic = "wave"; tip = "Talk (Ctrl+Space)"
	if ic != _shown: _shown = ic; _go.icon = Ui.icon(ic, 20); _go.tooltip_text = tip

func _process(_d: float) -> void:
	if sh and is_visible_in_tree(): _paint()
