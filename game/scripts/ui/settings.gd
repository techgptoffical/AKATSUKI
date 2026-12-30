class_name SettingsPage
extends PanelContainer
## Settings: AI providers with their logos, models per agent, voice, sound, permissions, the house, workflows and the display.
const TABS := [["providers", "AI providers", "plug"], ["models", "Agents and models", "brain"], ["usage", "Usage", "activity"], ["voice", "Voice", "mic"], ["sound", "Sound", "speaker"], ["may", "Permissions", "shield"], ["house", "House", "sun"], ["language", "Language", "globe"], ["flows", "Workflows", "clock"], ["about", "Display and about", "info"]]
const ENV_NOTE := "Keys are encrypted by Windows for your account and are sent only to the provider they belong to."
var sh: Shell
var tab := "providers"
var sel := ""
var stale := false
var _menu := {}
var _body: VBoxContainer
var _scroll: ScrollContainer
var _key: LineEdit
var _url: LineEdit
var _state: Label
var _meter: Control
var _probe := false

func setup(s: Shell) -> void:
	sh = s; add_theme_stylebox_override("panel", StyleBoxEmpty.new()); var l := Ui.col(3, [Ui.title("Settings"), Ui.gap(1, 14)]); l.custom_minimum_size.x = 216
	for t in TABS: var b := Ui.button(t[1], func(): open(t[0]), "quiet", t[2]); b.alignment = HORIZONTAL_ALIGNMENT_LEFT; b.custom_minimum_size.y = 38; b.size_flags_horizontal = SIZE_EXPAND_FILL; l.add_child(b); _menu[t[0]] = b
	_body = Ui.col(14); _body.custom_minimum_size.x = 0; _scroll = Ui.scroll(Ui.pad(_body, 0, 4, 18, 30)); add_child(Ui.pad(Ui.row(40, [l, _scroll]), 36, 28, 20, 0))

func open(t := "") -> void:
	if t != "": tab = t; sel = ""
	show(); _draw_tab()

func _draw_tab() -> void:
	stale = false; _meter = null
	for k in _menu: var on: bool = k == tab; _menu[k].add_theme_stylebox_override("normal", Ui.box(Color(1, 1, 1, 0.12) if on else Color.TRANSPARENT, 13, 12, Color.TRANSPARENT, 6)); _menu[k].add_theme_color_override("font_color", Ui.TXT if on else Ui.MID); _menu[k].add_theme_color_override("icon_normal_color", Ui.TXT if on else Ui.DIM)
	Ui.clear(_body); var full := tab == "providers"; _body.size_flags_horizontal = SIZE_EXPAND_FILL if full else SIZE_SHRINK_BEGIN; _body.custom_minimum_size.x = 0.0 if full else 820.0; _key = null; _url = null; _state = null
	match tab:
		"providers": _providers() if sel == "" else _provider()
		"models": _models()
		"usage": _usage()
		"voice": _voice()
		"sound": _sound()
		"may": _may()
		"house": _house()
		"flows": _flows()
		"about": _about()
		"language": _language()

func refresh() -> void:
	if not visible: return
	if _meter: _meter.queue_redraw()
	var typing: bool = (_key and (_key.has_focus() or _key.text != "")) or (_url and _url.has_focus())
	if stale and tab in ["providers", "models", "usage"]:
		if not typing: var at := _scroll.scroll_vertical; _draw_tab(); (func(): _scroll.scroll_vertical = at).call_deferred()
		elif _state: _state.text = sh.ai.state[sel].text

func _head(t: String, sub := "") -> void: _body.add_child(Ui.label(t, Ui.TXT, 18, 600)); if sub != "": _body.add_child(Ui.text(sub, Ui.MID))
func _line(t: String, sub: String, c: Control) -> Control:
	var v := Ui.col(2, [Ui.label(t, Ui.TXT, 14, 550)]); v.size_flags_horizontal = SIZE_EXPAND_FILL; v.size_flags_vertical = SIZE_SHRINK_CENTER
	if sub != "": v.add_child(Ui.text(sub, Ui.DIM, 13))
	c.size_flags_vertical = SIZE_SHRINK_CENTER; var r := Ui.row(20, [v, c]); r.custom_minimum_size.y = 44 if sub != "" else 34; return r
func _group(rows: Array) -> void:
	var v := Ui.col(10)
	for i in rows.size():
		if i > 0: v.add_child(Ui.rule())
		v.add_child(rows[i])
	_body.add_child(Ui.card(v, 16))
static func _switch(on: bool, fn: Callable) -> CheckButton: var c := CheckButton.new(); c.button_pressed = on; c.toggled.connect(fn); c.mouse_default_cursor_shape = CURSOR_POINTING_HAND; return c
func _slide(v: float, fn: Callable, hi := 1.0) -> HSlider: var s := HSlider.new(); s.max_value = hi; s.step = 0.01; s.value = v; s.custom_minimum_size = Vector2(190, 22); s.value_changed.connect(fn); return s
func _choice(names: Array, now_: int, fn: Callable) -> Control:
	var h := Ui.row(2); var p := PanelContainer.new(); p.add_theme_stylebox_override("panel", Ui.box(Ui.WELL, 3, Ui.ROUND)); p.add_child(h)
	for i in names.size(): var b := Ui.button(names[i], func(): fn.call(i); _draw_tab(), "quiet"); b.add_theme_font_size_override("font_size", 13); h.add_child(b); if i == now_: b.add_theme_stylebox_override("normal", Ui.box(Color(1, 1, 1, 0.17), 12, Ui.ROUND, Color.TRANSPARENT, 6)); b.add_theme_color_override("font_color", Ui.TXT)
	return p

# --- providers ------------------------------------------------------------------------------------------------------------------------
static func logo(id: String, size := 26) -> Control: var p := "res://assets/logos/%s.svg" % id; return Ui.picture(load(p), size) if ResourceLoader.exists(p) else Ui.glyph("plug", size, Ui.TXT)
func _tone(id: String) -> Array:
	if sh.ai.info[id].free == "gone": return ["Closed", Ui.DIM]
	return {"ready": ["Connected", Ui.GOOD], "busy": ["Connected", Ui.GOOD], "testing": ["Testing", Ui.WARN], "error": ["Needs attention", Ui.ACT]}.get(sh.ai.state[id].status, ["Not connected", Ui.DIM]) if sh.ai.cfg.on.get(id, true) or not sh.ai.has(id) else ["Switched off", Ui.DIM]

func _providers() -> void:
	_head("AI providers", "Connect one or more. Free models are always used first, the next provider takes over when a limit is reached, and nothing that costs money is ever used unless you allow it for that provider.")
	if not sh.ai.online():
		var v := Ui.col(5, [Ui.label("Start free, without a key", Ui.TXT, 16, 600), Ui.text("Kilo Gateway offers free models without an account or card. Good for trying everything now. For more speed and voice, add a free Groq key later.", Ui.MID)]); v.size_flags_horizontal = SIZE_EXPAND_FILL; _body.add_child(Ui.card(Ui.row(18, [logo("kilo", 34), v, Ui.button("Start free", start_free, "solid", "bolt")]), 20, 0.085))
	var g := GridContainer.new(); g.columns = 3; g.add_theme_constant_override("h_separation", 12); g.add_theme_constant_override("v_separation", 12); g.size_flags_horizontal = SIZE_EXPAND_FILL; _body.add_child(g)
	for id in sh.ai.cfg.order:
		var p: Dictionary = sh.ai.info[id]; var s := _tone(id); var b := Ui.button("", func(): sel = id; _draw_tab()); b.custom_minimum_size = Vector2(210, 104); b.size_flags_horizontal = SIZE_EXPAND_FILL; b.add_theme_stylebox_override("normal", Ui.box(Ui.CARD, 0, 18, Ui.LINE)); b.add_theme_stylebox_override("hover", Ui.box(Ui.RAISE, 0, 18, Ui.EDGE))
		var top := Ui.row(11, [logo(id), Ui.clip(Ui.label(p.name, Ui.TXT, 15, 600))]); var free: Array = {"yes": ["Free tier", Ui.GOOD], "no": ["Paid", Ui.DIM], "gone": ["Retired", Ui.DIM]}[p.free]; if p.get("keyless", false): free = ["Free, no key", Ui.GOOD]
		if p.get("custom", false): free = ["Your own", Ui.DIM]
		var v := Ui.col(0, [top, Ui.tall(Ui.gap(1, 1)), Ui.row(7, [Ui.dot(s[1]), Ui.label(s[0], s[1] if s[1] != Ui.DIM else Ui.MID, 13), Ui.gap(), Ui.label(free[0], Ui.DIM, 12)])]); var m := Ui.pad(v, 15, 15, 13, 13); m.set_anchors_and_offsets_preset(PRESET_FULL_RECT); m.mouse_filter = MOUSE_FILTER_IGNORE
		for c in m.find_children("*", "Control", true, false): c.mouse_filter = MOUSE_FILTER_IGNORE
		if p.free == "gone": m.modulate.a = 0.5
		b.add_child(m); g.add_child(b)
	_body.add_child(Ui.text("Free offers were checked on %s. %s" % [sh.ai.cat.get("checked", ""), ENV_NOTE], Ui.DIM, 13))

func start_free() -> void:
	var v := Ui.col(16, [Ui.row(12, [logo("kilo", 30), Ui.label("Connect Kilo Gateway?", Ui.TXT, 18, 600)]), Ui.text("Only its free models are used, so it costs nothing. The services behind them may keep what you send and use it for training. Do not send private information this way.", Ui.MID)]); v.add_child(Ui.row(8, [Ui.gap(), Ui.button("Not now", sh.close_sheet), Ui.button("Connect", func(): sh.close_sheet(); sh.ai.set_on("kilo", true), "solid")])); sh.sheet(v, 470)

func _provider() -> void:
	var ai := sh.ai; var p: Dictionary = ai.info[sel]; var s := _tone(sel); var gone: bool = p.free == "gone"; var keyless: bool = p.get("keyless", false); var back := Ui.button("All providers", func(): sel = ""; _draw_tab(), "quiet", "chevron_left"); back.size_flags_horizontal = SIZE_SHRINK_BEGIN; _body.add_child(back)
	var names := Ui.col(2, [Ui.label(p.name, Ui.TXT, 20, 650), Ui.row(7, [Ui.dot(s[1]), Ui.label(s[0], Ui.MID, 13)])]); names.size_flags_horizontal = SIZE_EXPAND_FILL; var top := Ui.row(16, [logo(sel, 42), names]); _body.add_child(top)
	if p.keys != "": top.add_child(Ui.button("Details" if gone else ("Website" if keyless else "Get a key"), func(): OS.shell_open(p.keys), "", "link_out", "Opens %s in your browser" % str(p.keys)))
	_body.add_child(Ui.text(p.note + (" If you add billing to that account, its calls can cost money and the app cannot tell." if p.get("free_rule", "") == "account" else ""), Ui.MID))
	if gone: return
	var form := Ui.col(11)
	if p.get("custom", false): _url = LineEdit.new(); _url.placeholder_text = "Address, such as https://example.com/v1"; _url.text = ai.url_of(sel); form.add_child(_url)
	if keyless: form.add_child(_line("Use without a key", "Free models only, with a limit per internet address", _switch(ai.cfg.on.get(sel, false), _keyless)))
	else:
		_key = LineEdit.new(); _key.secret = true; _key.size_flags_horizontal = SIZE_EXPAND_FILL; _key.placeholder_text = "Key saved. Paste a new one to replace it" if ai.keys.has(sel) else "Paste your API key"; _key.text_submitted.connect(func(_t): _save()); form.add_child(Ui.row(8, [_key, Ui.button("Save and test", _save, "solid", "key")]))
	_state = Ui.text(ai.state[sel].text, s[1] if s[1] != Ui.DIM else Ui.MID, 13); form.add_child(_state)
	if ai.has(sel):
		var h := Ui.row(8, [Ui.button("Test again", func(): ai.test(sel), "", "refresh")]); form.add_child(h)
		if ai.keys.has(sel): h.add_child(Ui.button("Remove key", func(): ai.set_key(sel, ""); _draw_tab(), "", "trash"))
		h.add_child(Ui.gap()); h.add_child(Ui.button("Earlier", func(): ai.move(sel, -1), "", "up", "Use this provider before others")); h.add_child(Ui.button("Later", func(): ai.move(sel, 1), "", "down", "Use this provider after others"))
	_body.add_child(Ui.card(form, 16)); var rows := []
	if ai.keys.has(sel): rows.append(_line("Use this provider", "", _switch(ai.cfg.on.get(sel, true), func(x): ai.set_on(sel, x))))
	if p.free == "no" or p.get("free_rule", "") == "zero_price": rows.append(_line("Allow paid models", "Off unless you decide otherwise. The provider can then charge your account.", _switch(ai.paid_ok(sel), _paid)))
	if not rows.is_empty() and not keyless: _group(rows)
	var c := ai.choices(sel)
	if not c.is_empty():
		_body.add_child(Ui.label("%d models available to you" % c.size(), Ui.TXT, 15, 600)); var v := Ui.col(9)
		for m in c.slice(0, 60):
			var r := Ui.row(7, [Ui.clip(Ui.label(m.id, Ui.TXT, 13))]); v.add_child(r)
			if m.vision: r.add_child(Ui.tag("Images", Ui.INFO))
			if m.get("audio", false): r.add_child(Ui.tag("Speech", Ui.INFO))
			r.add_child(Ui.tag("Free" if m.free else "Paid", Ui.GOOD if m.free else Ui.WARN))
		_body.add_child(Ui.card(v, 16))

func _keyless(on: bool) -> void:
	if on: _draw_tab(); start_free()
	else: sh.ai.set_on(sel, false)
func _paid(on: bool) -> void:
	if on: _ask_paid()
	else: sh.ai.set_paid(sel, false)

func _save() -> void:
	var ai := sh.ai; var p: Dictionary = ai.info[sel]; var k := _key.text.strip_edges()
	if p.get("custom", false):
		var u := _url.text.strip_edges()
		if not AiRouter.url_ok(u): _state.text = "The address must start with https://"; return
		if k == "" and ai.keys.has(sel) and u.trim_suffix("/") != ai.url_of(sel): _state.text = "Enter the key again for the new address, so the old one is not sent there."; return
		ai.set_url(sel, u)
	if k == "":
		if ai.keys.has(sel): ai.test(sel)
		else: _state.text = "Paste a key first."
		return
	var id := sel; ai.set_key(id, k); _key.clear(); _key.release_focus(); ai.test(id)

func _ask_paid() -> void:
	_draw_tab(); var id := sel; sh.sheet(Ui.col(16, [Ui.label("Allow paid models?", Ui.TXT, 18, 600), Ui.text("%s can then charge your account. This app cannot see or limit those charges, so set a spending limit on the provider's own site first." % sh.ai.info[id].name, Ui.MID), Ui.row(8, [Ui.gap(), Ui.button("Keep free only", sh.close_sheet), Ui.button("Allow paid models", func(): sh.ai.set_paid(id, true); sh.close_sheet(); _draw_tab(), "solid")])]), 470)

func _models() -> void:
	var ai := sh.ai; _head("Agents and models", "Automatic picks the best free model for each agent's kind of work and changes provider when a limit is reached. A model you choose is tried first."); var rows := []
	for a in sh.sim.agents:
		var o := OptionButton.new(); o.custom_minimum_size.x = 380; o.fit_to_longest_item = false; o.clip_text = true; var now_: String = ai.cfg.agents.get(a.slot_name, ""); var best := ai.plan_for(a.slot_name).filter(func(x): return x[0] + "|" + x[1] != now_); o.add_item("Automatic" + (": %s" % best[0][1] if not best.is_empty() else "")); o.set_item_metadata(0, "")
		for id in ai.cfg.order:
			if ai.has(id): for m in ai.choices(id): o.add_item("%s, %s%s" % [ai.info[id].name, m.id, "" if m.free else "  (paid)"]); o.set_item_metadata(o.item_count - 1, id + "|" + m.id)
		var at := 0
		for i in o.item_count: if o.get_item_metadata(i) == now_: at = i
		if now_ != "" and at == 0: o.add_item(now_.replace("|", ", ") + "  (not available now)"); o.set_item_metadata(o.item_count - 1, now_); at = o.item_count - 1
		o.select(at); o.item_selected.connect(func(i): ai.pin(a.slot_name, o.get_item_metadata(i))); var v := Ui.col(1, [Ui.label(a.info.display_name, Ui.TXT, 14, 550), Ui.label({"code": "Coding", "reason": "Reasoning", "write": "Writing", "fast": "Quick replies"}[ai.cat.agents[a.slot_name]], Ui.DIM, 13)]); v.size_flags_horizontal = SIZE_EXPAND_FILL; v.size_flags_vertical = SIZE_SHRINK_CENTER; rows.append(Ui.row(13, [Ui.face(a.info, 36), v, o]))
	_group(rows)

func _usage() -> void:
	var ai := sh.ai; _head("Usage today", "Counted by this app since midnight UTC. Limits appear when the provider reports them. Spending: 0, paid use is %s." % ("off everywhere" if not ai.cfg.paid.values().has(true) else "allowed for some providers")); var rows := []
	for id in ai.cfg.order:
		if not ai.has(id): continue
		var u := ai.used(id); var st: Dictionary = ai.state[id]; var lim: String = "%d requests left" % int(st.left_requests) if st.has("left_requests") else "Limit not reported"; var rest: float = ai.cool.get(id, 0.0) - ai.now()
		if rest > 0.0: lim = "Limit reached, back in " + AiRouter.span(rest)
		rows.append(_line(ai.info[id].name, lim, Ui.label("%d requests    %s in    %s out" % [u.calls, _n(u["in"]), _n(u.out)], Ui.MID, 13)))
	if rows.is_empty(): _body.add_child(Ui.text("No provider is connected yet.", Ui.DIM))
	else: _group(rows)
static func _n(v) -> String: return "%d" % v if v < 10000 else "%.0fk" % (v / 1000.0)

# --- the rest -------------------------------------------------------------------------------------------------------------------------
func _voice() -> void:
	var v := sh.voice; _head("Voice", "Press the microphone or Ctrl+Space and speak in English, Hindi or Hinglish. Say a name first to choose the agent: “%s, open YouTube”." % sh.brain.name_of("desktop")); var dev := OptionButton.new(); dev.custom_minimum_size.x = 330; dev.clip_text = true; dev.fit_to_longest_item = false
	for d in AudioServer.get_input_device_list(): dev.add_item(d); if d == v.cfg.device: dev.select(dev.item_count - 1)
	dev.item_selected.connect(func(i): v.put("device", dev.get_item_text(i))); _meter = Control.new(); _meter.custom_minimum_size = Vector2(150, 10); _meter.size_flags_vertical = SIZE_SHRINK_CENTER; _meter.draw.connect(func(): _meter.draw_style_box(Ui.box(Color(1, 1, 1, 0.08), 0, 5), Rect2(0, 0, 150, 10)); if v.level > 0.01: _meter.draw_style_box(Ui.box(Ui.GOOD, 0, 5), Rect2(0, 0, 150.0 * v.level, 10)))
	var ears := sh.ai.ears(); var heard := "Not connected. Groq is free and the fastest for speech." if ears.is_empty() else "%s, %s" % [sh.ai.info[ears[0][0]].name, ears[0][1]]
	_group([_line("Microphone", "Recording starts only when you ask for it", dev), _line("Test", "Speak and watch the level. What you say is treated as a normal message.", Ui.row(12, [_meter, Ui.button("Stop" if v.mode == "listening" else "Speak", func(): v.listen(); _draw_tab(), "", "mic")]))])
	_live_voice(v)
	_head2("Without live voice", "Used when no live service is connected or you switched it off. Speech becomes text first, and Windows reads the answers.")
	_group([_line("Speech recognition", heard, Ui.button("Providers", func(): open("providers"), "quiet")), _line("Read answers aloud", "", _choice(["When I speak", "Always", "Never"], ["voice", "always", "never"].find(v.cfg.replies), func(i): v.put("replies", ["voice", "always", "never"][i]))), _line("Keep the conversation going", "Listens again after an answer to something you said", _switch(v.cfg.follow, func(x): v.put("follow", x))), _line("Wake by name", "Say “Hey %s”. Windows listens on this PC only, nothing is recorded or sent until a name is heard. Works best in English." % sh.brain.name_of("desktop"), _switch(v.cfg.wake, func(x): v.put("wake", x)))])

func _head2(t: String, sub: String) -> void: _body.add_child(Ui.gap(1, 8)); _body.add_child(Ui.label(t, Ui.TXT, 16, 600)); if sub != "": _body.add_child(Ui.text(sub, Ui.MID, 13))
func _live_voice(v: Voice) -> void:
	## Real-time conversation: on or off, the language, the loudspeaker, and one voice per agent to choose and hear.
	var l := v.live; var p := l.service(); var there: bool = sh.ai.keys.has(p.id); _head2("Live conversation", "Talk with an agent as on the phone: speak over them, change the language in the middle, and let them work while you go on talking."); var state := "Ready. Free within Google's limits" if l.can() else ("Switched off" if there and v.cfg.live == "off" else ("Connected, but resting until the free allowance is back" if there else "Needs a free Google Gemini key"))
	var rows := [_line(p.name, state + ". Your voice is streamed to Google while you talk. On the free plan Google may use it to improve its products.", _switch(v.cfg.live != "off", func(x): v.put("live", "on" if x else "off"); _draw_tab()) if there else Ui.button("Connect", func(): open("providers"), "", "plug"))]
	rows.append(_line("Accent", "Agents always answer in the language you speak. This only sets how their voice sounds.", _choice(["Automatic", "Indian", "American", "British"], ["auto", "hi-IN", "en-US", "en-GB"].find(v.cfg.language), func(i): v.put("language", ["auto", "hi-IN", "en-US", "en-GB"][i]))))
	rows.append(_line("I listen with", "With loudspeakers, speak a little louder to interrupt, so agents do not hear themselves", _choice(["Loudspeakers", "Headphones"], 0 if v.cfg.echo == "speakers" else 1, func(i): v.put("echo", ["speakers", "headphones"][i])))); rows.append(_line("Keep transcripts", "Writes what was said into that agent's conversation, on this PC", _switch(v.cfg.transcripts, func(x): v.put("transcripts", x)))); _group(rows); rows = []
	_head2("Voices", "Every agent has their own. All of them are voices Google offers for this service.")
	for s in sh.brain.people: rows.append(_voice_row(v, s, there))
	_group(rows)
func _voice_row(v: Voice, s: String, there: bool) -> Control:
	var l := v.live; var all: Dictionary = l.service().voices; var o := OptionButton.new(); o.custom_minimum_size.x = 250; var a: Dictionary = sh.brain.people[s]; var names := all.keys(); names.sort_custom(func(x, y): return all[x][0] + x < all[y][0] + y)
	for n in names:
		o.add_item("%s, %s, %s" % [n, "female" if all[n][0] == "f" else "male", str(all[n][1]).to_lower()])
		if n == l.voice_of(s): o.select(o.item_count - 1)
	o.item_selected.connect(func(i): v.cfg.voices[s] = names[i]; v.put("voices", v.cfg.voices)); var b := Ui.tool("play", "Hear this voice", func(): pass, 38); b.disabled = not there; b.pressed.connect(_try_voice.bind(s, b))
	var row := _line(a.display_name, a.title, Ui.row(10, [o, b])); return row
func _try_voice(s: String, b: Button) -> void:
	b.disabled = true; var why := ""
	if sh.voice.cfg.live != "on" and not await sh.voice._agreed(s): why = "Live voice is switched off."
	else: why = await sh.voice.live.preview(s)
	if is_instance_valid(b): b.disabled = false
	if why != "": sh.toast(why, true)

func _sound() -> void:
	var p := sh.prefs; _head("Sound", "Quiet by default: only short sounds for a mission starting or finishing, a question for you, and the microphone.")
	_group([_line("Mute everything", "", _switch(p.mute, func(x): sh.put("mute", x)))]); var rows := []
	for r in [["interface", "Interface sounds", "Mission, questions and microphone"], ["voice", "Agent voices", "How loudly answers are read"], ["ambient", "Room ambience", "Off by default"], ["weather_sound", "Weather", "Heard only while it rains outside the house. Off by default"]]: rows.append(_line(r[1], r[2], _slide(p[r[0]], func(x): sh.put(r[0], x))))
	_group(rows)

func _may() -> void:
	_head("Permissions", "What agents may do on this PC. Payments and passwords are never touched."); var rows := []; var b := sh.brain
	_group([_line("How much may agents do?", "Full access: they do what you tell them without asking first. Deleting, sending, installing and signing in still ask when you did not ask for exactly that yourself." if b.full() else "Ask me: one question per job before an agent uses your computer. Deleting, sending, installing and similar steps always ask.", _choice(["Ask me", "Full access"], 1 if b.full() else 0, func(i): b.set_full(i == 1)))])
	for k in Brain.MAY_TEXT: rows.append(_line(Brain.MAY_TEXT[k][0], Brain.MAY_TEXT[k][1], _choice(["Off", "Ask", "Allow"], ["off", "ask", "allow"].find(sh.brain.may[k]), func(i): sh.brain.set_may(k, ["off", "ask", "allow"][i]))))
	_group(rows); _group([_line("Emergency stop", "Ctrl+Alt+Q stops everything from any program. When an agent has to borrow your own mouse or keyboard, clicking or typing yourself takes it back at once.", Ui.button("Stop everything", sh.front.stop, "", "stop"))])

func _house() -> void:
	var p := sh.prefs; _head("House", "Daylight follows the clock of this PC. Windows, garden, lamps and characters always share the same light and weather."); var hr := Ui.label("%02d:%02d" % [int(sh.world.sky.hour), int(fmod(sh.world.sky.hour, 1.0) * 60.0)], Ui.MID, 13)
	var rows := [_line("Time of day", "", _choice(["This PC's time", "Choose"], 0 if p.time < 0.0 else 1, func(i): sh.put("time", -1.0 if i == 0 else sh.world.sky.now_hour())))]
	if p.time >= 0.0: rows.append(_line("Hour", "", Ui.row(12, [_slide(p.time, func(x): sh.put("time", x); hr.text = "%02d:%02d" % [int(x), int(fmod(x, 1.0) * 60.0)], 23.99), hr])))
	rows.append(_line("Weather", "", _choice(["Clear", "Rain"], 0 if p.weather == "clear" else 1, func(i): sh.put("weather", ["clear", "rain"][i])))); _group(rows)
	_group([_line("Pace of life", "How fast the agents move about", _choice(["Normal", "Double"], 0 if p.pace < 1.5 else 1, func(i): sh.put("pace", [1.0, 2.0][i]))), _line("%s on the desktop" % sh.brain.name_of("desktop"), "Appears on your screen while working there", _switch(p.companion, func(x): sh.put("companion", x))), _line("Keep on the desktop", "Stays there when no work is going on, ready to talk at any time", _switch(p.stay, func(x): sh.put("stay", x)))])

func _flows() -> void:
	var f := sh.brain.flows; _head("Workflows", "Repeating jobs that run while AKATSUKI is open. Ask %s, for example: “Every day at 9:00, find the top technology news and summarise it.”" % sh.brain.name_of("automation")); var rows := []
	for w in f.list: rows.append(_line(w.name, "%s, %s: %s" % [w.when, sh.brain.name_of(w.agent), w.order], Ui.tool("trash", "Remove", func(): f.remove(w.name); _draw_tab())))
	if rows.is_empty(): _body.add_child(Ui.text("No workflows yet.", Ui.DIM))
	else: _group(rows)

func _language() -> void:
	_head("The language of the app", "Menus, settings, messages and what agents write by default. When you speak or write in another language, agents answer in that one.")
	var row := func(c: String, t: String, sub: String) -> Control: return _line(t, sub, Ui.tag("In use", Ui.ACT) if sh.prefs.language == c else Ui.button("Choose", func(): sh.put("language", c); Lang.use(c); _draw_tab(); sh.layout.call_deferred()))
	_group([row.call("auto", "Like Windows", Lang.label_of(Lang.system()))] + (Lang.OWN.keys() + Lang.ready_made()).map(func(c): return row.call(c, Lang.label_of(c), "")))
	_head("Further languages", "A connected free model translates the app once, about %d short texts. It takes some minutes and uses a part of today's free allowance. A machine made these texts, so they can contain mistakes." % Lang.texts("hi").size())
	if Lang.making != "":
		_state = Ui.text("", Ui.TXT); _body.add_child(Ui.card(Ui.row(12, [_state, Ui.button("Stop", func(): Lang.stop = true)]), 16)); _made_so_far(); return
	var open: Array = Lang.MORE.keys().filter(func(c): return c not in Lang.ready_made()); var o := OptionButton.new(); o.fit_to_longest_item = false; o.custom_minimum_size.x = 220
	for c in open: o.add_item(Lang.MORE[c])
	Ui.raw(o); _group([_line("Make this language", "", Ui.row(10, [o, Ui.button("Start", func(): _make(open[o.selected]), "solid")]))])
var _made := [0, 0]
func _made_so_far() -> void: if _state and tab == "language": _state.text = "Translating: %d of %d" % _made
func _make(c: String) -> void:
	if not sh.ai.online(): sh.toast("Connect an AI service first.", true); return
	_made = [0, Lang.texts("hi").size()]; var work := func() -> String: return await Lang.make(c, sh.ai, func(a: int, b: int): _made = [a, b]; _made_so_far())
	(func(): _draw_tab()).call_deferred(); var why: String = await work.call(); sh.toast("%s is ready." % Lang.MORE[c] if why == "" else why, why != "")
	if visible and tab == "language": _draw_tab()

func _about() -> void:
	var p := sh.prefs; _head("Display")
	_group([_line("Small effects", "Leaves, steam, fire and fireflies", _choice(["Off", "Some", "All"], p.quality, func(i): sh.put("quality", i))), _line("Developer mode", "Shows frame rate, memory, raw events and the model behind each answer", _switch(p.dev, func(x): sh.put("dev", x)))])
	_head("Shortcuts"); var rows := []
	for k in [["Ctrl+Space", "Speak"], ["Ctrl+K", "Write a message"], ["Ctrl+B", "Fold the sidebar"], ["Ctrl+.", "Stop everything"], ["F11", "House only, full screen"], ["Esc", "One step back"]]: rows.append(_line(k[1], "", Ui.tag(k[0], Ui.MID)))
	_group(rows); _head("About"); _body.add_child(Ui.text("AKATSUKI %s. An unofficial project. Your conversations, memories and missions are stored only on this PC, and are sent only to the AI services you connect. Missions you hand to the cloud also go to your own Cloudflare and GitHub accounts." % ProjectSettings.get_setting("application/config/version"), Ui.MID))
