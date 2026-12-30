class_name Companion
extends Window
## An agent on the real desktop: a small always-on-top figure with a bar that says what is being done, a stop button, and the question when one is open.
## It never takes the keyboard focus, so the program being worked in stays in front. Uses the agent's supplied sprite sheet at its exact size.
signal leave
const Z := 3
var agent: Agent
var sh: Shell
var t := 0.0
var figure := Control.new()
var who: PixelResident
var bar: PanelContainer
var _key := "?"
var _hit := Rect2()
var _settle := 0
var _down: Button
var resting := false              # no work going on: shows the last answer, ready to talk
var _still := 0.0
var _asked := -9.0                # when a question was last open: a second press on Allow must not land on Stop

func _init() -> void: visible = false          # must start hidden: a window that is restyled while shown stays invisible on Windows

func open(a: Agent, r_: PixelResident, s: Shell) -> void:
	agent = a; sh = s; who = r_ if r_ and r_.base else null; transparent = true; transparent_bg = true; borderless = true; always_on_top = true; unfocusable = true; title = "AKATSUKI, %s" % a.info.display_name; size = Vector2i(430, 330)
	figure.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST; figure.draw.connect(_paint); figure.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(figure); bar = PanelContainer.new(); bar.theme = Ui.theme(); bar.add_theme_stylebox_override("panel", Ui.box(Color(Ui.SOLID, 0.98), 13, 18, Ui.EDGE)); bar.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS; add_child(bar)
	var r := DisplayServer.screen_get_usable_rect(DisplayServer.get_primary_screen()); position = r.end - size - Vector2i(10, 0); window_input.connect(_click); show()

func _click(e: InputEvent) -> void:
	## The buttons answer by position alone. The usual way waits for Windows to report the pointer entering, which is not dependable for a window that never takes the focus.
	if not e is InputEventMouse: return
	var at: Button = null
	for b in bar.find_children("*", "Button", true, false):
		if b.is_queued_for_deletion(): continue
		var over: bool = b.get_global_rect().has_point(e.position); b.modulate = Color(1.25, 1.25, 1.25) if over else Color.WHITE
		if over: at = b
	if not e is InputEventMouseButton or e.button_index != MOUSE_BUTTON_LEFT: return
	if e.pressed: _down = at
	else:
		var was := _down; _down = null
		if at != null and at == was: at.pressed.emit()

func _process(d: float) -> void:
	t += d; figure.queue_redraw(); var q := sh.question()
	if not q.is_empty(): _asked = t
	var v := sh.voice; var busy := sh.brain.busy.has(agent.slot_name); var now_: String = sh.doing.get(agent.slot_name, "Ready")
	if v.mode == "listening": now_ = v.caption if v.caption != "" else "Listening"
	elif v.mode == "thinking": now_ = "Understanding"
	if resting and not sh.prefs.stay:                # goes away by itself once nobody is talking
		_still = 0.0 if busy or v.mode != "off" or not q.is_empty() else _still + d
		if _still > 20.0: leave.emit(); return
	var k := "%s %s %s %s %s %s" % [q.get("id", ""), now_, v.mode, busy, [sh.brain.real, sh.brain.want], sh.brain.memory.of(agent.slot_name).talk.size() if resting else 0]
	if k != _key:
		_key = k; _down = null; Ui.clear(bar); _fill(q, now_); _settle = 4
		for b in bar.find_children("*", "Button", true, false): b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _settle <= 0: return                   # laid out once: moving the bar on every frame would cancel a click in progress
	_settle -= 1
	bar.size = Vector2(272, 0); bar.position = Vector2(10, size.y - 10 - bar.size.y); var b := Rect2(bar.position, bar.size)
	if b == _hit: return
	_hit = b; var f := _body(); var y := size.y - 14.0
	# One outline round the bar and the figure. Windows neither draws nor clicks outside it, so the program underneath stays usable.
	mouse_passthrough_polygon = PackedVector2Array([b.position, Vector2(b.end.x, b.position.y), Vector2(b.end.x, y), Vector2(f.position.x, y), f.position, Vector2(f.end.x, f.position.y), Vector2(f.end.x, size.y), Vector2(b.position.x, size.y)])

func _body() -> Rect2:
	var r := Rect2(356 - 44, 240, 88, 90)
	if who: r = Rect2(356.0 - float(who.info.ox), 316.0 - float(who.info.oy), float(who.info.w), float(who.info.h))
	var left := maxf(r.position.x, 288.0); return Rect2(left, maxf(r.position.y, 0.0), minf(r.end.x, size.x) - left, size.y - maxf(r.position.y, 0.0))

func _fill(q: Dictionary, now_: String) -> void:
	if q.is_empty():
		var busy := sh.brain.busy.has(agent.slot_name) or not resting; var on := sh.voice.mode == "listening"; var mic := Ui.tool("mic", "Speak", func(): if t - _asked > 1.0: sh.voice.listen(agent.slot_name)); var end := Ui.tool("stop" if busy or sh.voice.mode != "off" else "close", "Stop", _end)
		if on: mic.add_theme_color_override("icon_normal_color", Ui.ACT)
		var line := Ui.row(8, [Ui.dot(Ui.ACT if busy or on else Ui.DIM, 8), _name(now_, busy), mic, end]); var talk: Array = sh.brain.memory.of(agent.slot_name).talk
		if busy or talk.is_empty() or talk[-1].who == "you": bar.add_child(line)
		else: bar.add_child(Ui.col(10, [Ui.text(str(talk[-1].text).left(220), Ui.TXT, 13), line]))
	else:
		_asked = t; var w: Array = q.get("words", ["Do not allow", "Allow"])
		bar.add_child(Ui.col(10, [Ui.text(q.title, Ui.TXT, 14), Ui.text(str(q.detail).left(160), Ui.MID, 13), Ui.row(6, [Ui.gap(), Ui.button(w[0], func(): sh.answer(false))] + ([Ui.button("Allow all", func(): sh.answer(true, true))] if q.get("all", false) else []) + [Ui.button(w[1], func(): sh.answer(true), "solid")])]))

func rest() -> void: resting = true; _still = 0.0
func _end() -> void:
	if t - _asked < 1.0: return
	if sh.brain.busy.has(agent.slot_name) or not resting: sh.front.stop(agent.slot_name)
	elif sh.voice.mode != "off": sh.voice.cancel()
	else:
		if sh.prefs.stay: sh.put("stay", false)
		leave.emit()

func _name(what: String, busy := true) -> Control: var v := Ui.col(0, [Ui.label(agent.info.display_name, Ui.TXT, 14, 600), Ui.clip(Ui.label(what, Ui.MID, 13)), Ui.clip(Ui.label("Please let go of the mouse" if sh.brain.want else "Borrowing mouse, keys" if sh.brain.real else ("You can keep working" if busy else "Press to talk"), Ui.WARN if sh.brain.real or sh.brain.want else Ui.DIM, 12))]); v.size_flags_horizontal = Control.SIZE_EXPAND_FILL; return v

func _paint() -> void:
	if agent == null: return
	if who:
		var n := "ponder" if not sh.question().is_empty() or fmod(t, 14.0) > 11.0 else "front_idle"; var r := who.row(n); var i := who.info; figure.draw_circle(Vector2(356, 314), 1, Color.TRANSPARENT)
		for k in 5: figure.draw_rect(Rect2(356 - 34 + absi(k - 2) * 10, 312 + k * 2, 68 - absi(k - 2) * 20, 2), Color(0, 0, 0, 0.35))
		figure.draw_texture_rect_region(who.base, Rect2(356.0 - float(i.ox), 316.0 - float(i.oy), float(i.w), float(i.h)), Rect2(int(t * float(r.get("fps", 6))) % int(r.n) * i.w, r.row * i.h, i.w, i.h)); return
	var c := Color(agent.info.color).lerp(Color("ffe2b0"), 0.35)
	for i in 7: figure.draw_rect(Rect2(356 - 9 + absi(i - 3) * 3, 250 + i * 3 + roundi(sin(t * 1.6) * 3.0), 21 - 6 * absi(i - 3), 3), c if i % 2 else c.lightened(0.3))
