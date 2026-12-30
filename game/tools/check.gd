extends SceneTree
## Loads every script in one process, so each parse error is reported once.
func _init() -> void:
	var bad := 0; var n := 0
	for f in _all("res://scripts") + _all("res://tools"):
		var s = load(f); n += 1
		if s == null or not (s as GDScript).can_instantiate(): bad += 1; print("BAD ", f)
	print("CHECKED %d scripts, %d bad" % [n, bad]); quit(1 if bad else 0)
func _all(d: String) -> Array:
	var o := []
	for f in DirAccess.get_files_at(d): if f.ends_with(".gd") and f != "check.gd": o.append(d.path_join(f))
	for x in DirAccess.get_directories_at(d): o += _all(d.path_join(x))
	return o
