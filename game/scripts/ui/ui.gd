class_name Ui
## The look of the app in one place: colours, type, spacing and the few controls every screen is built from.
const BG := Color("0d0e10"); const SOLID := Color("1b1c1f"); const CARD := Color(1, 1, 1, 0.05); const RAISE := Color(1, 1, 1, 0.09); const HOVER := Color(1, 1, 1, 0.145); const WELL := Color(0, 0, 0, 0.26)
const LINE := Color(1, 1, 1, 0.07); const EDGE := Color(1, 1, 1, 0.14)
const TXT := Color("f5f6f7"); const MID := Color("c0c3c8"); const DIM := Color("9498a0"); const INK := Color("111214")
const ACT := Color("ffffff"); const GOOD := Color("c6cad1"); const WARN := Color("ffffff"); const INFO := Color("d5d8dd")          # now, done, needs you, told by brightness and never by colour
const ROUND := 100
const FACE := "shader_type canvas_item; uniform vec4 back : source_color = vec4(0.13, 0.14, 0.17, 1.0); uniform float r = 0.5; uniform float px = 64.0; void fragment() { vec4 t = texture(TEXTURE, UV); vec2 q = abs(UV - 0.5) - (0.5 - r); float d = length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - r; vec3 c = mix(back.rgb * (1.15 - 0.5 * UV.y), t.rgb, t.a); COLOR = vec4(c, clamp(0.5 - d * px, 0.0, 1.0) * COLOR.a); }"
static var _fonts := {}
static var _icons := {}
static var _faces := {}
static var _face_shader: Shader

static func font(weight := 400) -> Font:
	if not _fonts.has(weight):
		var f := SystemFont.new(); f.font_names = PackedStringArray(["Segoe UI Variable Text", "Segoe UI Variable", "Segoe UI", "Inter", "sans-serif"]); f.font_weight = weight; f.antialiasing = TextServer.FONT_ANTIALIASING_GRAY; f.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_AUTO; f.hinting = TextServer.HINTING_LIGHT; f.generate_mipmaps = true; _fonts[weight] = f
	return _fonts[weight]

static func box(c: Color, pad := 10.0, r := 10, border := Color.TRANSPARENT, tall := -1.0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new(); s.bg_color = c; s.set_corner_radius_all(r); s.set_content_margin_all(pad); s.anti_aliasing = true; s.corner_detail = 8
	if tall >= 0.0: s.content_margin_top = tall; s.content_margin_bottom = tall
	if border.a > 0.0: s.border_color = border; s.set_border_width_all(1)
	return s

static func solid(pad := 14.0, r := 16) -> StyleBoxFlat:
	## For surfaces in a window of their own, where nothing behind can be blurred.
	var s := box(SOLID, pad, r, EDGE); s.shadow_color = Color(0, 0, 0, 0.4); s.shadow_size = 18; s.shadow_offset = Vector2(0, 6); return s
static func ring(r := ROUND, pad := 0.0) -> StyleBoxFlat: var s := box(Color.TRANSPARENT, pad, r, Color(1, 1, 1, 0.6)); return s

static func theme() -> Theme:
	var t := Theme.new(); t.default_font = font(); t.default_font_size = 14; var none := StyleBoxEmpty.new()
	for k in ["Label", "Button", "LineEdit", "OptionButton", "CheckButton", "CheckBox", "PopupMenu"]: t.set_color("font_color", k, TXT)
	for k in ["Button", "OptionButton", "CheckButton", "CheckBox"]:
		for s in ["font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]: t.set_color(s, k, TXT)
	t.set_color("font_disabled_color", "Button", Color(DIM, 0.55)); t.set_color("font_hover_color", "PopupMenu", TXT); t.set_color("default_color", "RichTextLabel", TXT); t.set_color("selection_color", "RichTextLabel", Color(1, 1, 1, 0.22)); t.set_font("bold_font", "RichTextLabel", font(650)); t.set_font("normal_font", "RichTextLabel", font()); t.set_font_size("normal_font_size", "RichTextLabel", 15); t.set_font_size("bold_font_size", "RichTextLabel", 15); t.set_constant("line_separation", "RichTextLabel", 5)
	t.set_stylebox("panel", "PanelContainer", none); t.set_stylebox("panel", "TooltipPanel", box(SOLID, 10, 9, EDGE, 6)); t.set_color("font_color", "TooltipLabel", TXT); t.set_font_size("font_size", "TooltipLabel", 13)
	for k in ["Button", "OptionButton"]:
		t.set_stylebox("normal", k, box(RAISE, 15, ROUND, Color.TRANSPARENT, 8)); t.set_stylebox("hover", k, box(HOVER, 15, ROUND, Color.TRANSPARENT, 8)); t.set_stylebox("pressed", k, box(CARD, 15, ROUND, Color.TRANSPARENT, 8)); t.set_stylebox("disabled", k, box(Color(1, 1, 1, 0.035), 15, ROUND, Color.TRANSPARENT, 8)); t.set_stylebox("focus", k, ring())
	for k in ["CheckButton", "CheckBox"]:
		for s in ["normal", "hover", "pressed", "hover_pressed", "disabled"]: t.set_stylebox(s, k, none)
		t.set_stylebox("focus", k, ring(12))
	for s in ["normal", "hover", "pressed", "disabled"]: t.set_stylebox(s + "_mirrored", "OptionButton", t.get_stylebox(s, "OptionButton"))
	t.set_stylebox("panel", "PopupMenu", box(SOLID, 7, 14, EDGE)); t.set_stylebox("hover", "PopupMenu", box(HOVER, 8, 9)); t.set_constant("v_separation", "PopupMenu", 11); t.set_font_size("font_size", "PopupMenu", 14)
	t.set_stylebox("normal", "LineEdit", box(WELL, 16, ROUND, LINE, 10)); t.set_stylebox("focus", "LineEdit", box(WELL, 16, ROUND, Color(1, 1, 1, 0.4), 10)); t.set_stylebox("read_only", "LineEdit", box(CARD, 16, ROUND, LINE, 10)); t.set_color("font_placeholder_color", "LineEdit", DIM); t.set_color("caret_color", "LineEdit", TXT); t.set_color("selection_color", "LineEdit", Color(1, 1, 1, 0.22))
	for b in ["VScrollBar", "HScrollBar"]: for s in ["scroll", "grabber", "grabber_highlight", "grabber_pressed"]: t.set_stylebox(s, b, box(Color.TRANSPARENT if s == "scroll" else Color(1, 1, 1, 0.1 if s == "grabber" else 0.26), 2.5, 3))
	t.set_stylebox("slider", "HSlider", _bar(Color(1, 1, 1, 0.14))); t.set_stylebox("grabber_area", "HSlider", _bar(TXT)); t.set_stylebox("grabber_area_highlight", "HSlider", _bar(TXT)); t.set_icon("grabber", "HSlider", _knob(TXT)); t.set_icon("grabber_highlight", "HSlider", _knob(Color.WHITE)); t.set_icon("grabber_disabled", "HSlider", _knob(DIM))
	for s in [["checked", true], ["unchecked", false], ["checked_disabled", true], ["unchecked_disabled", false]]: t.set_icon(s[0], "CheckButton", _switch(s[1])); t.set_icon(s[0], "CheckBox", _tick(s[1]))
	t.set_icon("arrow", "OptionButton", icon("chevron_down", 16)); t.set_constant("arrow_margin", "OptionButton", 12); return t

static func _bar(c: Color) -> StyleBoxFlat: var s := box(c, 0, 2); s.content_margin_top = 2; s.content_margin_bottom = 2; return s
static func _svg(s: String) -> Texture2D: var im := Image.new(); im.load_svg_from_string(s, 3.0); im.generate_mipmaps(); var t := ImageTexture.create_from_image(im); t.set_size_override(im.get_size() / 3); return t
static func _knob(c: Color) -> Texture2D: return _svg('<svg xmlns="http://www.w3.org/2000/svg" width="16" height="16"><circle cx="8" cy="8" r="7" fill="#%s"/></svg>' % c.to_html(false))
static func _switch(on: bool) -> Texture2D: return _svg('<svg xmlns="http://www.w3.org/2000/svg" width="40" height="24"><rect x="1" y="1" width="38" height="22" rx="11" fill="#ffffff" fill-opacity="%s"/><circle cx="%d" cy="12" r="8.5" fill="#%s"/></svg>' % ["0.95" if on else "0.16", 28 if on else 12, "17181a" if on else "d5d8dd"])
static func _tick(on: bool) -> Texture2D: return _svg('<svg xmlns="http://www.w3.org/2000/svg" width="22" height="22"><rect x="1.5" y="1.5" width="19" height="19" rx="6" fill="#ffffff" fill-opacity="%s" stroke="#ffffff" stroke-opacity="0.35"/>%s</svg>' % ["0.95" if on else "0.06", '<path d="M6.5 11.5l3 3 6-7" fill="none" stroke="#17181a" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"/>' if on else ""])

static func icon(name_: String, size := 20) -> Texture2D:
	## Icons are drawn three times larger than shown, so they stay sharp at every window size.
	var k := "%s %d" % [name_, size]
	if not _icons.has(k):
		var im: Image = (load("res://assets/icons/%s.svg" % name_) as Texture2D).get_image(); var t := ImageTexture.create_from_image(im); t.set_size_override(Vector2i(size, size)); _icons[k] = t
	return _icons[k]

static func picture(tex: Texture2D, size: float, c := Color.WHITE) -> TextureRect:
	var r := TextureRect.new(); r.texture = tex; r.custom_minimum_size = Vector2(size, size); r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED; r.modulate = c; r.mouse_filter = Control.MOUSE_FILTER_IGNORE; r.size_flags_vertical = Control.SIZE_SHRINK_CENTER; return r
static func glyph(name_: String, size := 20, c := MID) -> TextureRect: return picture(icon(name_, size), size, c)

static func face_of(slot: String) -> Texture2D:
	## The owner's supplied portrait. Null when none was supplied.
	if not _faces.has(slot):
		var p := Simulation.cast_dir().path_join(slot + "_face.png"); _faces[slot] = null
		if FileAccess.file_exists(p):
			var im := Image.load_from_file(p)
			if im and not im.is_empty() and im.get_width() <= 1024: im.generate_mipmaps(); _faces[slot] = ImageTexture.create_from_image(im)
	return _faces[slot]

static func face(a: Dictionary, size: float, round_ := 0.32) -> Control:
	var t := face_of(a.slot)
	if t:
		if _face_shader == null: _face_shader = Shader.new(); _face_shader.code = FACE
		var r := picture(t, size); var m := ShaderMaterial.new(); m.shader = _face_shader; m.set_shader_parameter("back", Color(a.color).lerp(Color("2a2c2f"), 0.86)); m.set_shader_parameter("r", round_); m.set_shader_parameter("px", size * 1.3); r.material = m; return r
	var p := PanelContainer.new(); p.custom_minimum_size = Vector2(size, size); p.size_flags_vertical = Control.SIZE_SHRINK_CENTER; p.mouse_filter = Control.MOUSE_FILTER_IGNORE; p.add_theme_stylebox_override("panel", box(Color(a.color).lerp(Color("2a2c2f"), 0.86), 0, int(size * round_)))
	var l := label(str(a.display_name).left(1).to_upper(), TXT, int(size * 0.42), 600); l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER; p.add_child(l); return p

static func label(s: String, c := TXT, px := 14, weight := 400) -> Label:
	var l := Label.new(); l.text = s; l.add_theme_color_override("font_color", c); l.add_theme_font_size_override("font_size", px)
	if weight != 400: l.add_theme_font_override("font", font(weight))
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE; return l
static func text(s: String, c := MID, px := 14) -> Label: var l := label(s, c, px); l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; l.size_flags_horizontal = Control.SIZE_EXPAND_FILL; l.custom_minimum_size.x = 60; return l
static func raw(c: Control) -> Control: c.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED; return c          # words of the owner or of an agent
static func clip(l: Label) -> Label: l.clip_text = true; l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS; l.size_flags_horizontal = Control.SIZE_EXPAND_FILL; l.custom_minimum_size.x = 20; return l

static func button(s: String, fn: Callable, kind := "", ic := "", tip := "") -> Button:
	## kind: "" ordinary, "solid" the one main action, "quiet" text only
	var b := Button.new(); b.text = s; b.tooltip_text = tip; b.add_theme_font_override("font", font(550)); b.size_flags_vertical = Control.SIZE_SHRINK_CENTER; b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	if fn.is_valid(): b.pressed.connect(fn)
	if ic != "": b.icon = icon(ic, 18); b.add_theme_constant_override("h_separation", 7); b.add_theme_color_override("icon_normal_color", MID)
	if kind == "solid":
		b.add_theme_stylebox_override("normal", box(Color("f1f2f4"), 17, ROUND, Color.TRANSPARENT, 8)); b.add_theme_stylebox_override("hover", box(Color.WHITE, 17, ROUND, Color.TRANSPARENT, 8)); b.add_theme_stylebox_override("pressed", box(Color("cfd2d7"), 17, ROUND, Color.TRANSPARENT, 8))
		for k in ["normal", "hover", "pressed", "focus", "hover_pressed"]: b.add_theme_color_override("font_color" if k == "normal" else "font_%s_color" % k, INK); b.add_theme_color_override("icon_%s_color" % k, INK)
	elif kind == "quiet":
		b.add_theme_stylebox_override("normal", box(Color.TRANSPARENT, 12, ROUND, Color.TRANSPARENT, 7)); b.add_theme_stylebox_override("hover", box(Color(1, 1, 1, 0.08), 12, ROUND, Color.TRANSPARENT, 7)); b.add_theme_stylebox_override("pressed", box(Color(1, 1, 1, 0.12), 12, ROUND, Color.TRANSPARENT, 7)); b.add_theme_color_override("font_color", MID)
	return b

static func tool(ic: String, tip: String, fn: Callable, size := 34, px := 20) -> Button:
	var b := Button.new(); b.icon = icon(ic, px); b.tooltip_text = tip; b.custom_minimum_size = Vector2(size, size); b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER; b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND; b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if fn.is_valid(): b.pressed.connect(fn)
	b.add_theme_stylebox_override("normal", box(Color.TRANSPARENT, 0, ROUND)); b.add_theme_stylebox_override("hover", box(Color(1, 1, 1, 0.1), 0, ROUND)); b.add_theme_stylebox_override("pressed", box(Color(1, 1, 1, 0.16), 0, ROUND)); b.add_theme_stylebox_override("focus", ring())
	for k in [["normal", MID], ["hover", TXT], ["pressed", TXT], ["focus", TXT]]: b.add_theme_color_override("icon_%s_color" % k[0], k[1])
	return b
static func orb(ic: String, tip: String, fn: Callable, size := 40) -> Button:
	## The round white button: the main action of a message box or a conversation.
	var b := tool(ic, tip, fn, size); b.add_theme_stylebox_override("normal", box(Color("f1f2f4"), 0, ROUND)); b.add_theme_stylebox_override("hover", box(Color.WHITE, 0, ROUND)); b.add_theme_stylebox_override("pressed", box(Color("cfd2d7"), 0, ROUND))
	for k in ["normal", "hover", "pressed", "focus"]: b.add_theme_color_override("icon_%s_color" % k, INK)
	return b

static func row(sep := 8, kids := []) -> HBoxContainer: var h := HBoxContainer.new(); h.add_theme_constant_override("separation", sep); kids.map(h.add_child); return h
static func col(sep := 8, kids := []) -> VBoxContainer: var v := VBoxContainer.new(); v.add_theme_constant_override("separation", sep); kids.map(v.add_child); return v
static func gap(x := 0.0, y := 0.0) -> Control: var c := Control.new(); c.custom_minimum_size = Vector2(x, y); c.mouse_filter = Control.MOUSE_FILTER_IGNORE; c.size_flags_horizontal = Control.SIZE_EXPAND_FILL if x == 0.0 and y == 0.0 else Control.SIZE_FILL; return c
static func wide(c: Control) -> Control: c.size_flags_horizontal = Control.SIZE_EXPAND_FILL; return c
static func tall(c: Control) -> Control: c.size_flags_vertical = Control.SIZE_EXPAND_FILL; return c
static func pad(c: Control, l := 0, t := 0, r := 0, b := 0) -> MarginContainer:
	var m := MarginContainer.new()
	for k in [["left", l], ["top", t], ["right", r], ["bottom", b]]: m.add_theme_constant_override("margin_" + k[0], k[1])
	m.add_child(c); m.size_flags_horizontal = Control.SIZE_EXPAND_FILL; return m
static func card(c: Control, pad_ := 16, fill := 0.05) -> PanelContainer: var p := PanelContainer.new(); Glass.on(p, pad_, 16.0, "pane", {"fill": fill}); p.add_child(c); p.size_flags_horizontal = Control.SIZE_EXPAND_FILL; return p
static func meter(v: float, high := 5) -> Control:
	var c := Control.new(); c.custom_minimum_size.y = high; c.draw.connect(func(): c.draw_style_box(box(Color(1, 1, 1, 0.1), 0, 3), Rect2(Vector2.ZERO, c.size)); if v > 0.005: c.draw_style_box(box(Color(1, 1, 1, 0.8), 0, 3), Rect2(0, 0, maxf(c.size.x * v, float(high)), high))); return c
static func empty(ic: String, head_: String, why: String, more: Control = null, top := 0) -> Control:
	## A page without content says what will appear there.
	var t := text(why, MID, 15); t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; var h := label(head_, TXT, 22, 600); var v := col(14, [glyph(ic, 36, MID), h, t]); v.custom_minimum_size.x = 520; v.size_flags_horizontal = Control.SIZE_EXPAND | Control.SIZE_SHRINK_CENTER; v.size_flags_vertical = Control.SIZE_EXPAND | Control.SIZE_SHRINK_CENTER; if more: v.add_child(more); more.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	for c in [v.get_child(0), h]: c.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	return pad(v, 0, top, 0, 0 if top else 70)
static func title(s: String) -> Label: return label(s, TXT, 26, 600)
static func head(s: String) -> Label: return label(s, TXT, 15, 600)
static func arrive(c: CanvasItem, secs := 0.2) -> void: c.modulate.a = 0.0; c.create_tween().tween_property(c, "modulate:a", 1.0, secs).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
static func rule() -> ColorRect: var r := ColorRect.new(); r.color = LINE; r.custom_minimum_size.y = 1; r.mouse_filter = Control.MOUSE_FILTER_IGNORE; return r
static func scroll(c: Control) -> ScrollContainer: var s := ScrollContainer.new(); s.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED; s.size_flags_vertical = Control.SIZE_EXPAND_FILL; s.size_flags_horizontal = Control.SIZE_EXPAND_FILL; c.size_flags_horizontal = Control.SIZE_EXPAND_FILL; s.add_child(c); return s
static func clear(c: Node) -> void: for k in c.get_children(): c.remove_child(k); k.queue_free()
static func tag(s: String, c := MID) -> Label: var l := label(s, INK if c == ACT else c, 12, 600); l.add_theme_stylebox_override("normal", box(Color("f1f2f4") if c == ACT else Color(1, 1, 1, 0.09), 10, ROUND, Color.TRANSPARENT, 3)); l.size_flags_vertical = Control.SIZE_SHRINK_CENTER; return l
static func dot(c: Color, size := 7.0) -> Control: var d := Control.new(); d.custom_minimum_size = Vector2(size, size); d.size_flags_vertical = Control.SIZE_SHRINK_CENTER; d.mouse_filter = Control.MOUSE_FILTER_IGNORE; d.draw.connect(func(): d.draw_circle(d.size / 2.0, size / 2.0, c, true, -1.0, true)); return d

static func bb(s: String) -> String:
	## Markdown from a model -> safe rich text: headings, bold, lists and code. Everything else stays plain.
	s = s.replace("[", "[lb]"); var out := ""; var code := false
	for l in s.split("\n"):
		if l.strip_edges().begins_with("```"): code = not code; continue
		if code: out += "[color=#d9dbdf]%s[/color]\n" % l; continue
		var x := RegEx.new(); x.compile("^#{1,6}\\s+(.*)$"); var m := x.search(l)
		if m: l = "[b]%s[/b]" % m.get_string(1).replace("**", "")
		else:
			x.compile("^(\\s*)[-*]\\s+"); l = x.sub(l, "$1•  "); x.compile("\\*\\*(.+?)\\*\\*"); l = x.sub(l, "[b]$1[/b]", true); x.compile("`([^`]+)`"); l = x.sub(l, "[color=#d9dbdf]$1[/color]", true)
		out += l + "\n"
	return out.strip_edges()
