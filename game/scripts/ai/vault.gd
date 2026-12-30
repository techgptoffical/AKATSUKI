class_name Vault
extends RefCounted
## API keys at rest. Encrypted with Windows data protection (DPAPI) for the signed-in Windows account, so the file is useless elsewhere.
## Keys travel to the helper through its input stream, never on a command line, and are never written in plain text.
const FILE := "user://keys.dat"
const HEAD := "$ErrorActionPreference='Stop'; try { Add-Type -AssemblyName System.Security } catch {}; $e=[Text.Encoding]::UTF8.GetBytes('akatsuki-hq'); $b=[Convert]::FromBase64String([Console]::In.ReadLine()); "
const SEAL := HEAD + "[Console]::Out.WriteLine([Convert]::ToBase64String([Security.Cryptography.ProtectedData]::Protect($b,$e,'CurrentUser')))"
const OPEN := HEAD + "[Console]::Out.WriteLine([Convert]::ToBase64String([Security.Cryptography.ProtectedData]::Unprotect($b,$e,'CurrentUser')))"

static func _run(script: String, line: String) -> String:
	var root := OS.get_environment("SystemRoot"); var exe := root + "\\System32\\WindowsPowerShell\\v1.0\\powershell.exe"
	var p := OS.execute_with_pipe(exe, ["-NoProfile", "-NonInteractive", "-ExecutionPolicy", "Bypass", "-Command", script])
	if p.is_empty(): return ""
	var io: FileAccess = p.stdio; io.store_line(line); io.flush(); var out := ""; var until := Time.get_ticks_msec() + 20000
	while Time.get_ticks_msec() < until:
		var got := io.get_line()
		if got != "": out += got
		if out != "" and not OS.is_process_running(p.pid): break
		if out == "" and not OS.is_process_running(p.pid): break
		OS.delay_msec(10)
	if OS.is_process_running(p.pid): OS.kill(p.pid)
	return out.strip_edges()

static func save(keys: Dictionary, file := FILE) -> bool:
	if keys.is_empty():
		if FileAccess.file_exists(file): DirAccess.remove_absolute(ProjectSettings.globalize_path(file))
		return true
	var sealed := _run(SEAL, Marshalls.utf8_to_base64(JSON.stringify(keys)))
	if sealed.length() < 40: return false
	var tmp := FileAccess.open(file + ".new", FileAccess.WRITE)
	if tmp == null: return false
	tmp.store_string(sealed); tmp.close(); return DirAccess.rename_absolute(ProjectSettings.globalize_path(file + ".new"), ProjectSettings.globalize_path(file)) == OK

static func load_keys(file := FILE) -> Dictionary:
	if not FileAccess.file_exists(file): return {}
	var clear := _run(OPEN, FileAccess.get_file_as_string(file)); var d = JSON.parse_string(Marshalls.base64_to_utf8(clear)) if clear != "" else null
	return d if d is Dictionary else {}
