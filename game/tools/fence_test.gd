extends SceneTree
## The one-program limit of the desktop helper. Reads only: nothing is opened, clicked or typed.
func _initialize() -> void: _go()
func _go() -> void:
	var d := Desk.new(); root.add_child(d); d.only = "Calculator"; var bad := 0; await process_frame
	var w := await d.ask("windows"); print("windows shown: ", w.get("windows", []).size())
	for t in [["open", {"target": "Notepad"}], ["open", {"target": "https://example.com", "url": true}], ["files", {"action": "list", "path": "C:/"}], ["read", {"path": "C:/x.txt"}], ["look", {"title": "Notepad"}], ["focus", {"title": "Chrome"}], ["key", {"keys": "alt+tab"}], ["key", {"keys": "win+r"}], ["click", {"x": 5, "y": 5}], ["look", {}], ["type", {"text": "x"}]]:
		var r := await d.ask(t[0], t[1]); if r.ok and not (t[0] in ["look", "type"] and w.get("windows", []).size() > 0): bad += 1
		print(t, " -> ", r.ok, " ", str(r.get("text", "")).left(60))
	print("FENCE ", "PASS" if bad == 0 and w.ok else "FAIL"); d.queue_free(); await process_frame; quit()
