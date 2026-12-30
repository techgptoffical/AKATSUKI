extends SceneTree
func _init() -> void:
	var f := FileAccess.open(OS.get_cmdline_user_args()[0], FileAccess.WRITE); f.store_string("AKATSUKI is built with the Godot Engine (https://godotengine.org).\n\n" + Engine.get_license_text() + "\n\nParts used by the Godot Engine\n==============================\n")
	for c in Engine.get_copyright_info():
		f.store_string("\n" + c.name + "\n")
		for p in c.parts: f.store_string("  Copyright: %s\n  License: %s\n" % ["; ".join(p.copyright), p.license])
	var l := Engine.get_license_info()
	for k in l: f.store_string("\n\n---- %s ----\n%s\n" % [k, l[k]])
	quit()
