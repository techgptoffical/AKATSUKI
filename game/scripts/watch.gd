class_name Watch
extends RefCounted
## Looks after the app from a thread of its own. When the app itself has stood still for a while, the moment is written to standstill.txt; when it does
## not come back at all, the app is started again and the stuck one is closed. Missions are on disk and can be continued.
const NOTE := 6                   # seconds without a single frame
const AGAIN := 45
static var beat := 0
static var doing := ""            # what was going on, for the note. Kinds of work only, never the owner's words
var _t := Thread.new()
var _quit := false
var file := ""
var note := NOTE
var again := AGAIN

func begin(path: String) -> void: file = path; _t.start(_look)
func end() -> void:
	_quit = true
	if _t.is_started(): _t.wait_to_finish()
func _look() -> void:
	var was := -1; var still := 0
	while not _quit:
		for i in 10: if not _quit: OS.delay_msec(100)
		# Counted in looks and not by the clock, so that a sleeping PC does not count as a standstill.
		still = still + 1 if beat == was else 0; was = beat
		if still == note: _write("stood still for %d s" % still)
		if still >= again: _write("started again after %d s" % still); OS.create_process(OS.get_executable_path(), ["--", "--returned"]); OS.kill(OS.get_process_id()); return
func _write(what: String) -> void:
	var old := FileAccess.get_file_as_string(file).right(6000) if FileAccess.file_exists(file) else ""; var f := FileAccess.open(file, FileAccess.WRITE)
	if f: f.store_string(old + "%s  %s. At work: %s\n" % [Time.get_datetime_string_from_system(false, true), what, doing if doing != "" else "nobody"]); f.close()
