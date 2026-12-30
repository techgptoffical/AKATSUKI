extends SceneTree
## The language system without a window: composed lines, names, numbers, words of the owner, every text in both languages.
var n := 0
var bad := 0
func ok(c: bool, w: String) -> void:
	n += 1
	if not c: bad += 1; print("FAIL ", w)
func has_hindi(s: String) -> bool: return s.unicode_at(0) > 0 and Array(s.split("")).any(func(c): return c.unicode_at(0) >= 0x900 and c.unicode_at(0) < 0x980)
func _init() -> void:
	var people: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/agents.json")).agents; Lang.names = people.map(func(a): return a.display_name)
	for c in ["hi", "hi_Latn"]:
		Lang.use(c); var t: Dictionary = Lang.texts(c); ok(t.size() > 900, "%s has only %d texts" % [c, t.size()]); ok(t.keys().size() == Lang.texts("hi").keys().size(), c + " misses texts")
		for k in t: if str(t[k]).strip_edges() == "": ok(false, "empty: " + k)
	Lang.use("hi")
	for s in ["Waiting for you, today", "Live, your cloud", "Recorded, this PC", "Settings", "Take over", "1. The page opens filled in. Go to the summary", "12 pictures", "One decision waits for you.", "Aaj"]:
		var o := Lang.say(s); print("  %s => %s" % [s, o]); if s != "Aaj": ok(has_hindi(o), "not Hindi: %s => %s" % [s, o])
		else: ok(o == s, "changes unknown words")
		ok(o.count(",") >= s.count(","), "a part is lost: %s => %s" % [s, o])
	ok(not Lang.say("Waiting for you, today").contains("you"), "half translated"); ok(Lang.say("12 pictures").contains("12"), "the number is lost"); ok(Lang.say("3 decisions wait for you.").contains("3"), "the number is lost")
	Lang.use("en"); ok(Lang.say("Settings") == "Settings", "English is changed"); ok("ur" in Lang.RTL and "ar" in Lang.RTL and "hi" not in Lang.RTL, "writing direction")
	ok(Lang._fits("%d of %d steps", "{2} میں سے {1}") and not Lang._fits("%d of %d steps", "میں سے {1}") and not Lang._fits("Close", " ") and not Lang._fits("%d files", "{3}") and not Lang._fits("Live", "لاpا") and Lang._fits("AI", "AI سروس"), "damaged texts of a model are accepted")
	print("LANGUAGE %d/%d %s" % [n - bad, n, "PASS" if bad == 0 else "FAIL"]); quit(1 if bad else 0)
