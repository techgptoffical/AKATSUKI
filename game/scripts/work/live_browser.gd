class_name LiveBrowser
extends Control
## The real picture of the browser an agent is using in the owner's cloud. It comes straight from that browser over its own
## DevTools connection, frame by frame, and nothing is drawn in between. Mouse and keys go there only after the owner has taken over.
signal changed
const WAIT := 12.0
var link: WebSocketPeer
var state := "off"                # off, opening, live, ended
var url := ""
var frames := 0
var steer := false
var until := 0.0                  # the session's own end: free browser time is scarce, so nothing keeps it open longer
var page := Vector2(1280, 800)
var _tex: ImageTexture
var _t := 0.0
var _n := 0
var _asked := false

func _init() -> void: focus_mode = FOCUS_ALL; custom_minimum_size = Vector2(320, 200); clip_contents = true
func _notification(w: int) -> void: if w == NOTIFICATION_EXIT_TREE: stop()

static func good(address: String, testing := false) -> bool: return address.begins_with("wss://live.browser.run/") or (testing and address.begins_with("ws://127.0.0.1:"))
func start(address: String, end: float, testing := false) -> bool:
	stop(); if not good(address, testing): return false
	link = WebSocketPeer.new(); link.inbound_buffer_size = 16 * 1024 * 1024; link.max_queued_packets = 4096; until = end; frames = 0; _t = 0.0; _asked = false
	if link.connect_to_url(address) != OK: link = null; return false
	_to("opening"); return true
func stop() -> void:
	steer = false; if link == null: return
	if link.get_ready_state() == WebSocketPeer.STATE_OPEN: _send("Page.stopScreencast")
	link.close(); link = null; _to("ended")
func _to(s: String) -> void: if s != state: state = s; queue_redraw(); changed.emit()
func _send(method: String, params := {}) -> void: if link and link.get_ready_state() == WebSocketPeer.STATE_OPEN: _n += 1; link.send_text(JSON.stringify({"id": _n, "method": method, "params": params}))

func _process(d: float) -> void:
	if link == null: return
	link.poll(); _t += d; var s := link.get_ready_state()
	if s == WebSocketPeer.STATE_CLOSED or Time.get_unix_time_from_system() > until or (state == "opening" and _t > WAIT): stop(); return
	if s != WebSocketPeer.STATE_OPEN: return
	if not _asked: _asked = true; _send("Page.enable"); _send("Page.startScreencast", {"format": "jpeg", "quality": 60, "maxWidth": 1600, "maxHeight": 1000, "everyNthFrame": 1})
	var newest := ""
	while link and link.get_available_packet_count() > 0:
		var j = JSON.parse_string(link.get_packet().get_string_from_utf8()); if not j is Dictionary: continue
		match str(j.get("method", "")):
			"Page.screencastFrame":
				newest = j.params.data; var m: Dictionary = j.params.get("metadata", {}); page = Vector2(float(m.get("deviceWidth", page.x)), float(m.get("deviceHeight", page.y))); _send("Page.screencastFrameAck", {"sessionId": int(j.params.sessionId)})
			"Page.frameNavigated": if str(j.params.frame.get("parentId", "")) == "": url = str(j.params.frame.url); changed.emit()
	if newest != "": _show(Marshalls.base64_to_raw(newest))

func _show(b: PackedByteArray) -> void:
	var im := Image.new(); if im.load_jpg_from_buffer(b) != OK: return
	if _tex and Vector2i(_tex.get_size()) == im.get_size(): _tex.update(im)
	else: _tex = ImageTexture.create_from_image(im)
	frames += 1; _to("live"); queue_redraw()

func area() -> Rect2:
	## Where the picture lies: whole page window, never stretched.
	var p := _tex.get_size() if _tex else page; var k := minf(size.x / p.x, size.y / p.y); return Rect2((size - p * k) * 0.5, p * k)
func _draw() -> void:
	draw_style_box(Ui.box(Ui.WELL, 0, 12), Rect2(Vector2.ZERO, size))
	if _tex and state == "live": draw_texture_rect(_tex, area(), false)
	if steer: draw_rect(area(), Color(1, 1, 1, 0.75), false, 2.0)

# --- the owner's hands --------------------------------------------------------------------------------------------------------------------
func _gui_input(e: InputEvent) -> void:
	if not steer or state != "live": return
	if e is InputEventMouse:
		var a := area(); var p: Vector2 = (e.position - a.position) / a.size * page; if e is InputEventMouseButton: grab_focus()
		if not Rect2(Vector2.ZERO, page).has_point(p): return
		var at := {"x": p.x, "y": p.y, "modifiers": _mods(e)}
		if e is InputEventMouseMotion: at["type"] = "mouseMoved"; at["button"] = "left" if e.button_mask & MOUSE_BUTTON_MASK_LEFT else "none"; at["buttons"] = int(e.button_mask) & 1
		elif e.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			if not e.pressed: return
			at["type"] = "mouseWheel"; at["deltaX"] = 0; at["deltaY"] = 120 if e.button_index == MOUSE_BUTTON_WHEEL_DOWN else -120
		elif e.button_index == MOUSE_BUTTON_LEFT: at["type"] = "mousePressed" if e.pressed else "mouseReleased"; at["button"] = "left"; at["buttons"] = 1 if e.pressed else 0; at["clickCount"] = 2 if e.double_click else 1
		else: return
		_send("Input.dispatchMouseEvent", at); accept_event()
	elif e is InputEventKey:
		const NAMES := {KEY_ENTER: ["Enter", 13], KEY_KP_ENTER: ["Enter", 13], KEY_BACKSPACE: ["Backspace", 8], KEY_TAB: ["Tab", 9], KEY_DELETE: ["Delete", 46], KEY_LEFT: ["ArrowLeft", 37], KEY_UP: ["ArrowUp", 38], KEY_RIGHT: ["ArrowRight", 39], KEY_DOWN: ["ArrowDown", 40], KEY_HOME: ["Home", 36], KEY_END: ["End", 35], KEY_PAGEUP: ["PageUp", 33], KEY_PAGEDOWN: ["PageDown", 34]}
		accept_event()
		if e.keycode in NAMES:
			var k: Array = NAMES[e.keycode]; var o := {"type": "keyDown" if e.pressed else "keyUp", "key": k[0], "code": k[0], "windowsVirtualKeyCode": k[1], "modifiers": _mods(e)}
			if k[0] == "Enter" and e.pressed: o["text"] = "\r"
			_send("Input.dispatchKeyEvent", o)
		elif e.pressed and e.unicode > 0 and not e.ctrl_pressed: _send("Input.dispatchKeyEvent", {"type": "char", "text": String.chr(e.unicode)})
static func _mods(e: InputEventWithModifiers) -> int: return int(e.alt_pressed) + 2 * int(e.ctrl_pressed) + 8 * int(e.shift_pressed)
