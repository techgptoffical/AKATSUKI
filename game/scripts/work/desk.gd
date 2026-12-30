class_name Desk
extends Node
## The line to the desktop helper (tools/helper/Helper.cs): starts it when first needed, sends one request at a time per id, and passes its events on.
signal heard(e: Dictionary)          # wake word, live caption, emergency key, the owner touching mouse or keyboard
var pid := -1
var _io: FileAccess
var _thread: Thread
var _wait := {}
var _n := 0
var _lock := Mutex.new()
var hotkey := false
var only := ""                       # a test may limit the helper to one program

static func path() -> String:
	return ProjectSettings.globalize_path("res://").path_join("../build/helper/AkatsukiHelper.exe").simplify_path() if OS.has_feature("editor") else OS.get_executable_path().get_base_dir().path_join("AkatsukiHelper.exe")
func present() -> bool: return FileAccess.file_exists(path())
func alive() -> bool: return pid > 0 and OS.is_process_running(pid)

func wake() -> bool:
	if alive(): return true
	_close()
	if not present(): return false
	var p := OS.execute_with_pipe(path(), [])
	if p.is_empty(): return false
	pid = p.pid; _io = p.stdio; _thread = Thread.new(); _thread.start(_read.bind(_io, pid)); return true

func _read(io: FileAccess, who: int) -> void:
	while true:
		var l := io.get_line()
		if l == "":
			if not OS.is_process_running(who): break
			OS.delay_msec(5); continue
		var j := JSON.new()
		if j.parse(l) == OK and j.data is Dictionary: _got.call_deferred(j.data)
	_gone.call_deferred(who)

func _got(d: Dictionary) -> void:
	if d.has("event"):
		if d.event == "ready": hotkey = d.get("hotkey", false)
		heard.emit(d); return
	var id := int(d.get("id", 0))
	if _wait.has(id): _wait[id] = d

func _gone(who: int) -> void:
	if who == pid: for id in _wait: if _wait[id] == null: _wait[id] = {"ok": false, "text": "The desktop helper stopped"}

func ask(op: String, args := {}, secs := 40.0) -> Dictionary:
	if only == "": return await _ask(op, args, secs)
	var d := args.duplicate(); var no := await _fence(op, d)
	if no != "": return {"ok": false, "text": no}
	var r := await _ask(op, d, secs)
	if op == "windows" and r.ok: r.windows = r.windows.filter(func(w): return w.title == only)
	return r

func _fence(op: String, d: Dictionary) -> String:
	## Used by supervised tests: one named program may be opened, seen and controlled, and nothing else.
	match op:
		"open": return "" if not d.get("url", false) and str(d.target).to_lower() == only.to_lower() else "Only %s may be opened" % only
		"files", "read": return "Files are closed off"
		"key": if RegEx.create_from_string("(?i)win|alt|ctrl").search(str(d.get("keys", ""))): return "Those keys are closed off"
		"click": if not d.has("element") or d.has("x") or d.has("y"): return "Look first, then click a control by its number"
	if op not in ["look", "focus", "close", "click", "type", "key", "scroll"]: return ""
	if str(d.get("title", "")) != "" and only.to_lower() not in str(d.title).to_lower(): return "Only %s may be used" % only
	var w := await _ask("windows"); var it: Array = w.get("windows", []).filter(func(x): return x.title == only)
	if it.is_empty(): return "%s is not open" % only
	if op in ["look", "focus", "close"]: d["title"] = only
	elif not it[0].active:
		var f := await _ask("focus", {"title": only})
		if not f.ok: return str(f.text)
	return ""

func _ask(op: String, args := {}, secs := 40.0) -> Dictionary:
	if not wake(): return {"ok": false, "text": "The desktop helper is missing. Reinstall AKATSUKI with AkatsukiHelper.exe beside it"}
	_n += 1; var id := _n; var d := args.duplicate(); d["op"] = op; d["id"] = id; _wait[id] = null; _io.store_line(JSON.stringify(d)); _io.flush()
	var end := Time.get_ticks_msec() + int(secs * 1000)
	while _wait[id] == null and Time.get_ticks_msec() < end: await get_tree().process_frame
	var r = _wait[id]; _wait.erase(id); return r if r != null else {"ok": false, "text": "The desktop helper did not answer in time"}

func halt() -> void:
	if alive(): _n += 1; _io.store_line(JSON.stringify({"op": "halt", "id": _n})); _io.flush()

func _close() -> void:
	if pid > 0 and OS.is_process_running(pid): OS.kill(pid)
	if _thread and _thread.is_started(): _thread.wait_to_finish()
	pid = -1; _io = null
func _exit_tree() -> void: _close()
