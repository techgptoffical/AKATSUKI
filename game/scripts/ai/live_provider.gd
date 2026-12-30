class_name LiveProvider
extends RefCounted
## Missions done by the connected AI services. Command plans, the team works in parallel where the plan allows, each agent with its own
## tools (see work/crew.gd), Recovery retries a bounded number of times, Oversight reviews, and nothing leaves the app's own mission
## folder until the owner approves it. Without a connected service no mission starts: nothing is ever acted out.
signal line(text: String, bad: bool)
const ROOT := "user://missions"
const RISKY := ["exe", "bat", "cmd", "ps1", "vbs", "vbe", "wsf", "wsh", "scr", "msi", "lnk", "dll", "reg", "com", "hta", "cpl", "url", "pif", "jse", "scf", "inf"]
const VERBS := {"engineering": "AgentCoding", "research": "AgentResearching"}
## Models do not always close the marks, so a header is one line however it ends, and a file also ends where the next begins.
const FILE_FORM := "(?ms)^[ \\t]*={2,}[ \\t]*FILE:[ \\t]*([^\\r\\n]+?)[ \\t]*=*[ \\t]*\\r?\\n(.*?)(?:^[ \\t]*={2,}[ \\t]*END\\b[^\\r\\n]*|(?=^[ \\t]*={2,}[ \\t]*FILE:)|\\z)"
const FORMAT := "Deliver every file complete, never shortened, in exactly this form, with a relative path:\n===FILE: folder/name.ext===\ncontents\n===END===\nPut a short plain summary of what you did before the files. If no file is needed, just write the result."
var bus: EventBus
var missions := {}
var brain: Brain
var router: AiRouter
var people: Dictionary = {}       # slot -> agent info, for names and personalities
var attach: Array = []            # material for the next mission: {name, text} or {name, image}
var root := ROOT
var out_dir := ""
var _day := ""

func setup(r: AiRouter, agents: Array, at := ROOT, export_to := "") -> void:
	router = r; root = at; out_dir = export_to if export_to != "" else OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS).path_join("AKATSUKI")
	for a in agents: people[a.slot] = a
	bus.event.connect(_note); _restore()

func say(slot: String) -> String: return people[slot].display_name if people.has(slot) else slot
func open_missions() -> Array: return missions.values().filter(func(m): return m.phase == "paused")

func step(dt: float, _ready_at_desk: Callable) -> void:
	for m in missions.values():
		if m.phase == "briefing":
			m.timer -= dt
			if m.timer <= 0.0: m.phase = "running"
		elif m.phase == "running": _run(m)

func start(goal: String, lead := "command") -> String:
	## Returns the mission's id, or "" when no AI service is connected.
	if router == null or not router.online() or goal.strip_edges() == "": return ""
	var id := new_id()
	missions[id] = {"id": id, "goal": goal, "lead": lead, "tasks": [], "team": ["command"], "phase": "planning", "timer": 0.0, "progress": 0.0, "started": bus.clock, "attach": attach, "files": {}, "exported": ""}
	attach = []; bus.send("MissionAssigned", id, "command", {"goal": goal, "team": ["command"]}); _plan(missions[id]); return id

func new_id() -> String:
	var d := Time.get_date_string_from_system().replace("-", ""); var n := 1
	while missions.has("M%s-%02d" % [d, n]) or DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(root.path_join("M%s-%02d" % [d, n]))): n += 1
	return "M%s-%02d" % [d, n]

func halt_for_cloud(m: Dictionary) -> void:
	## Work in progress here gives up, so that the same step is never done in two places. Finished steps stay.
	for t in m.tasks: t["run"] = t.get("run", 0) + 1; if t.state != "done": t.state = "waiting"
	bus.send("MissionFailed", m.id, "command", {"team": m.team, "why": "It moves to the cloud"})

func bring_home(m: Dictionary, phase: String) -> void:
	## A mission returns from the cloud: finished work waits for the owner's approval like any other.
	for f in m.files: _put(root.path_join(m.id).path_join("files").path_join(f), str(m.files[f]))
	if phase == "done": _ask_owner(m); return
	m.phase = "paused" if phase == "paused" else "cancelled"; _save(m)

func _material(m: Dictionary) -> String:
	var s := ""
	for a in m.attach: if a.has("text"): s += "\n<material name=\"%s\">\n%s\n</material>\n" % [a.name, a.text]
	return s

func _user(text: String, m: Dictionary, with_images: bool) -> Dictionary:
	var pics: Array = m.attach.filter(func(a): return a.has("image")) if with_images else []
	if pics.is_empty(): return {"role": "user", "content": text}
	var parts := [{"type": "text", "text": text}]
	for p in pics: parts.append({"type": "image_url", "image_url": {"url": p.image}})
	return {"role": "user", "content": parts}

func _plan(m: Dictionary) -> void:
	var team := ""
	for k in Crew.DO: if k not in ["command", "recovery", "resources"]: team += "- %s: %s Tools: %s\n" % [k, Crew.DO[k], ", ".join(Crew.HAS[k])]
	var ask := "Goal from the owner:\n%s\n%s\nPlan the smallest set of tasks (1 to 6) that fully delivers this goal, using only agents who are needed.%s The agents:\n%s\nAnswer with JSON only:\n{\"tasks\":[{\"agent\":\"engineering\",\"name\":\"short title, at most 5 words\",\"brief\":\"exact instructions and the file names to produce\",\"needs\":[0]}]}\n\"needs\" lists the numbers of earlier tasks whose results this one uses, counting from 0. Tasks that do not depend on each other run at the same time. Avoid two tasks writing the same file. Write the names of the tasks in the language of the goal." % [m.goal, _material(m), "" if m.get("lead", "command") == "command" else " The owner gave this to %s, who must do the main part." % m.lead, team]
	var msgs := [{"role": "system", "content": brain.persona("command")}, _user(ask, m, false)]; var tasks := []
	for go in 2:
		var r := await router.call_agent("command", msgs, false, 90000.0, _wait_note(m, {}))
		if m.phase != "planning": return
		if not r.ok: _pause(m, r); return
		tasks = read_plan(r.text)
		if not tasks.is_empty(): break
		msgs.append({"role": "assistant", "content": r.text}); msgs.append({"role": "user", "content": "That was not valid JSON in the requested form. Send only the JSON."})
	if tasks.is_empty(): tasks = [_task(m.lead if m.get("lead", "command") != "command" else "knowledge", "Carry out the goal", m.goal, [])]; line.emit("The plan could not be read, so one agent takes the whole goal.", true)
	if (tasks.size() > 1 or tasks[0].agent in ["engineering", "creative", "automation"]) and tasks[-1].agent != "oversight": tasks.append(_task("oversight", "Review the result", "Check the team's work against the goal. List real problems, or say it is ready.", range(tasks.size())))
	m.tasks = tasks; _gather(m); m.phase = "briefing"; m.timer = 7.0; _save(m)
	bus.send("AgentPlanning", m.id, "command", {"tasks": tasks.map(func(t): return t.name)})

func _gather(m: Dictionary) -> void:
	for t in m.tasks: if t.agent not in m.team: m.team.append(t.agent)
	bus.send("AgentCollaborating", m.id, "command", {"team": m.team.filter(func(x): return x != "command")})

static func _task(agent: String, name: String, brief: String, needs: Array) -> Dictionary: return {"agent": agent, "name": name, "brief": brief, "needs": needs, "left": 1.0, "total": 1.0, "state": "waiting", "result": "", "tries": 0, "note": "", "since": 0.0}

static func read_plan(text: String) -> Array:
	var a := text.find("{"); var b := text.rfind("}"); var out := []
	if a < 0 or b <= a: return []
	var j := JSON.new()
	if j.parse(text.substr(a, b - a + 1)) != OK or not j.data is Dictionary or not j.data.get("tasks") is Array: return []
	for t in j.data.tasks.slice(0, 7):
		if not t is Dictionary: continue
		var who := str(t.get("agent", "")).to_lower().strip_edges()
		if not Crew.DO.has(who) or who == "recovery": who = "knowledge"
		var needs := []
		if t.get("needs") is Array: for n in t.needs: if (n is float or n is int) and int(n) >= 0 and int(n) < out.size() and int(n) not in needs: needs.append(int(n))
		out.append(_task(who, str(t.get("name", "Task %d" % (out.size() + 1))).left(48), str(t.get("brief", "")).left(6000), needs))
	return out

func _run(m: Dictionary) -> void:
	var done := 0; var busy := {}
	for t in m.tasks:
		if t.state in ["active", "recovering"]: busy[t.agent] = true
		if t.state == "done": done += 1
	m.progress = float(done) / m.tasks.size()
	if done == m.tasks.size(): _ask_owner(m); return
	for i in m.tasks.size():
		var t: Dictionary = m.tasks[i]
		if t.state == "waiting" and not busy.has(t.agent) and t.needs.all(func(k): return m.tasks[int(k)].state == "done"):
			t.state = "active"; t.since = bus.clock; busy[t.agent] = true; bus.send(VERBS.get(t.agent, "AgentWorking"), m.id, t.agent, {"task": t.name}); bus.send("ToolExecutionStarted", m.id, t.agent, {"task": t.name}); _work(m, t)

func _wait_note(m: Dictionary, t: Dictionary) -> Callable:
	return func(s: float): (t if not t.is_empty() else m)["note"] = "queued, free again in " + AiRouter.span(s); line.emit("Every free option is at its limit. Waiting %s for the next one." % AiRouter.span(s))

func _work(m: Dictionary, t: Dictionary) -> void:
	var prior := ""; var room := 60000
	for k in range(m.tasks.size()):
		var o: Dictionary = m.tasks[k]
		if o.state == "done" and (t.agent == "oversight" or float(k) in t.needs or k in t.needs): var cut: String = o.result.left(mini(28000, room)); room -= cut.length(); prior += "\n<material name=\"%s by %s\">\n%s\n</material>\n" % [o.name, o.agent, cut]
	var pics: bool = m.attach.any(func(a): return a.has("image")) and t.needs.is_empty()
	var ask := "The owner's goal:\n%s\n%s%s\nYour task: %s\n%s\n\n%s" % [m.goal, _material(m), prior, t.name, t.brief, FORMAT if t.agent != "oversight" else "Files delivered: %s\nAutomatic check: %s\n" % [", ".join(m.files.keys().map(func(f): return "%s (%d characters)" % [f, str(m.files[f]).length()])) if not m.files.is_empty() else "none", "; ".join(Checks.files(m.files)) if not Checks.files(m.files).is_empty() else "no faults found"] + "Write the review as plain text. Only if you must correct a file, include the corrected file complete.\n" + FORMAT]
	t["run"] = t.get("run", 0) + 1; var mine: int = t.run; var alive := func() -> bool: return m.phase == "running" and t.run == mine
	var msgs := [{"role": "system", "content": brain.persona(t.agent) + "\n\n" + Crew.sheet(t.agent, ["start_mission", "cloud_mission", "delegate"])}, _user(ask, m, pics)]; var text := ""; var via := ""; var seen: Dictionary = m.files.duplicate(); var fixes := 0
	while true:
		var ctx := {"exact": true, "mission": m.id, "goal": m.goal, "files": seen, "alive": alive, "vision": pics, "patience": 90000.0, "waiting": _wait_note(m, t), "steps": 24 if t.agent == "desktop" else 9}
		var r := await brain.work(t.agent, msgs, ctx)
		t["done"] = t.get("done", []) + r.get("done", []); brain.state.emit(t.agent, "")
		if not alive.call() or r.get("stopped", false):
			if t.run == mine and t.state != "done": t.state = "waiting"
			return
		if not r.ok:
			t.tries += 1
			if t.tries > 2: t.state = "waiting"; t.tries = 0; _pause(m, r); return
			t.state = "recovering"; bus.send("MissionCheckpointSaved", m.id, "recovery", {"task": t.name}); bus.send("AgentRecovering", m.id, "recovery", {"task": t.name, "helping": t.agent}); line.emit(r.text, true)
			await router._sleep(6.0 * t.tries, router.stop_id)
			if not alive.call(): t.state = "waiting"; return
			t.state = "active"; bus.send("AgentTaskCompleted", m.id, "recovery", {"task": "Restored " + t.name}); continue
		text += r.text; via = r.via; t.note = ""
		if r.get("cut", false) and msgs.size() < 30: msgs.append({"role": "assistant", "content": r.text}); msgs.append({"role": "user", "content": "You were cut off. Continue exactly where you stopped, with no repetition or comment."}); continue
		var made := {}
		for f in read_files(text): made[f[0]] = f[1]; seen[f[0]] = f[1]
		var bad: Array = Checks.files(seen) if t.agent in ["engineering", "creative"] and not made.is_empty() else []            # a real check, then a chance to repair
		for f in _promised(m, t): if not seen.keys().any(func(s): return s.get_file().to_lower() == f): bad.append("%s was asked for but not delivered" % f)
		t["faults"] = bad
		if bad.is_empty() or fixes >= 2: break
		fixes += 1; t.note = "repairing %d fault%s" % [bad.size(), "" if bad.size() == 1 else "s"]; line.emit("%s: the file check found %d fault%s. Sent back for repair." % [say(t.agent), bad.size(), "" if bad.size() == 1 else "s"])
		bus.send("ToolUsed", m.id, t.agent, {"task": "Checked the files", "ok": false, "result": "; ".join(bad.slice(0, 4))}); msgs.append({"role": "assistant", "content": text.left(60000)}); msgs.append({"role": "user", "content": "An automatic check of your files found:\n- %s\nSend each file that needs changing again, complete, in the same ===FILE=== form." % "\n- ".join(bad.slice(0, 20))}); text = ""
	var due := _promised(m, t)
	if not due.is_empty() and not due.any(func(f): return seen.keys().any(func(s): return s.get_file().to_lower() == f)):        # nothing of what was asked for: never call that done
		t.state = "waiting"; t.tries = 0; _pause(m, {"text": "“%s” was not done: %s was asked for but not delivered. Continue it to try again, or choose another model for %s." % [t.name, due[0], say(t.agent)]}); return
	t.result = text; t["via"] = via
	for f in seen: if m.files.get(f) != seen[f]: m.files[f] = seen[f]; _put(root.path_join(m.id).path_join("files").path_join(f), seen[f])
	t.left = 0.0; t.state = "done"; _save(m); bus.send("AgentTaskCompleted", m.id, t.agent, {"task": t.name, "via": via})
	brain.memory.learn(t.agent, "%s: did “%s” for the mission “%s”" % [Time.get_date_string_from_system(), t.name, str(m.goal).left(90)])

func _promised(m: Dictionary, t: Dictionary) -> Array:
	## File names in this task's instructions that no other worker was told about, so this one must deliver them.
	var r := RegEx.new(); r.compile("(?i)\\b\\w[\\w.-]*\\.(?:html?|css|js|svg|json|md|py|txt|csv|docx)\\b"); var out := []
	if t.agent not in ["engineering", "creative", "knowledge", "automation"]: return out
	for x in r.search_all(t.brief):
		var n := x.get_string().to_lower()
		if n not in out and n not in ["node.js", "next.js", "vue.js", "three.js", "d3.js"] and not m.tasks.any(func(o): return o != t and o.agent != "oversight" and n in o.brief.to_lower()): out.append(n)
	return out

func _put(path: String, text: String) -> bool:
	## A .docx is written by agents as Markdown and turned into a real Word document here.
	if path.get_extension().to_lower() != "docx": return _write(path, text)
	var b: PackedByteArray = Checks.docx(text); var full := ProjectSettings.globalize_path(path); DirAccess.make_dir_recursive_absolute(full.get_base_dir()); var f := FileAccess.open(full, FileAccess.WRITE)
	if f == null or b.is_empty(): return false
	f.store_buffer(b); return f.get_error() == OK

static func safe_path(p: String) -> String:
	## Relative, inside the mission folder, no reserved Windows names, and nothing that runs on a double click.
	var parts := PackedStringArray(); var bad := RegEx.new(); bad.compile("[<>:\"|?*\\x00-\\x1f]")
	for s in p.replace("\\", "/").split("/", false):
		s = bad.sub(s, "_", true).strip_edges().rstrip(". ")
		if s in ["", ".", ".."]: continue
		if s.get_basename().get_slice(".", 0).to_upper() in ["CON", "PRN", "AUX", "NUL", "COM1", "COM2", "COM3", "COM4", "LPT1", "LPT2", "LPT3"]: s = "_" + s
		parts.append(s.left(80))
	if parts.is_empty(): return ""
	var out := "/".join(parts.slice(-6)); return out + ".txt" if out.get_extension().to_lower() in RISKY else out

static func read_files(text: String) -> Array:
	var out := []; var r := RegEx.new(); r.compile(FILE_FORM)
	for m in r.search_all(text):
		var body := m.get_string(2); var p := safe_path(m.get_string(1).trim_prefix("`").trim_suffix("`")); var f := RegEx.new(); f.compile("(?s)\\A\\s*```[^\\n]*\\n(.*?)\\n?```\\s*\\z"); var w := f.search(body)
		if w: body = w.get_string(1) + "\n"
		if p != "" and out.size() < 60: out.append([p, body])
	return out

static func plain(text: String) -> String:
	## A result without its file bodies, for the notes and the screen.
	var r := RegEx.new(); r.compile(FILE_FORM); return r.sub(text, "(file: $1)", true).strip_edges()

func notes(m: Dictionary) -> String:
	var s := "# %s\n\nMission %s\n" % [m.goal, m.id]
	for t in m.tasks: if t.result != "": s += "\n## %s\n%s, %s\n\n%s\n" % [t.name, say(t.agent), t.get("via", ""), plain(t.result)]
	return s

func _ask_owner(m: Dictionary) -> void:
	m.phase = "approval"; m.progress = 1.0; _write(root.path_join(m.id).path_join("Team notes.md"), notes(m)); _save(m)
	bus.send("WaitingForApproval", m.id, "oversight" if "oversight" in m.team else "command", {"what": "The work is finished. Save %s to\n%s?" % ["the team notes" if m.files.is_empty() else "%d file%s and the team notes" % [m.files.size(), "" if m.files.size() == 1 else "s"], target(m)]})

func target(m: Dictionary) -> String:
	var r := RegEx.new(); r.compile("[^\\p{L}\\p{N} _-]+"); return out_dir.path_join((m.id + " " + r.sub(m.goal, "", true).strip_edges().left(40)).strip_edges())

func approve(id: String, yes: bool) -> void:
	var m: Dictionary = missions.get(id, {"phase": ""})
	if m.phase != "approval": return
	bus.send("ApprovalResolved", id, "oversight", {"approved": yes})
	if not yes: line.emit("Not saved to Documents. The work stays in the app's mission folder.", false); m.phase = "cancelled"; _save(m); bus.send("MissionCancelled", id, "command", {"team": m.team}); return
	var to := target(m); var ok := _write(to.path_join("Team notes.md"), notes(m))
	for f in m.files: ok = _put(to.path_join(f), m.files[f]) and ok
	if not ok: line.emit("Some files could not be written to %s. Check free space and folder access, then approve again." % to, true); _ask_owner(m); return
	m.exported = to; m.phase = "done"; _save(m); line.emit("Saved to " + to, false); bus.send("MissionCompleted", id, "command", {"team": m.team, "seconds": bus.clock - m.started})

func cancel(id: String) -> void:
	var m: Dictionary = missions.get(id, {"phase": "done"})
	if m.phase in ["done", "cancelled"]: return
	m.phase = "cancelled"; _save(m); bus.send("MissionCancelled", id, "command", {"team": m.team})

func _pause(m: Dictionary, r: Dictionary) -> void:
	m.phase = "paused"; m["note"] = r.text; _save(m); line.emit("%s paused: %s. Finished steps are kept. Open Missions to resume it." % [m.id, str(r.text).trim_suffix(".")], true); bus.send("MissionFailed", m.id, "command", {"team": m.team, "why": r.text})

func pause(id: String) -> void:
	## By the owner. An answer that is still on its way is dropped, finished steps are kept.
	var m: Dictionary = missions.get(id, {})
	if m.get("phase", "") in ["planning", "briefing", "running"]: _pause(m, {"text": "Paused by you"})

func resume(id := "") -> bool:
	var open := open_missions(); var m: Dictionary = missions.get(id, {}) if id != "" else (open[-1] if not open.is_empty() else {})
	if m.is_empty() or m.phase != "paused" or not router.online(): return false
	m["note"] = ""
	if m.tasks.is_empty(): m.phase = "planning"; _plan(m); return true
	for t in m.tasks: if t.state != "done": t.state = "waiting"
	_gather(m); m.phase = "briefing"; m.timer = 5.0; return true

# --- disk -----------------------------------------------------------------------------------------------------------------------------
func _write(path: String, text: String) -> bool:
	var full := ProjectSettings.globalize_path(path); DirAccess.make_dir_recursive_absolute(full.get_base_dir()); var f := FileAccess.open(full, FileAccess.WRITE)
	if f == null: return false
	f.store_string(text); return f.get_error() == OK

func _save(m: Dictionary) -> void: _write(root.path_join(m.id).path_join("mission.json"), JSON.stringify(m, "\t"))

func _restore() -> void:
	var ids := Array(DirAccess.get_directories_at(root)) if DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(root)) else []; ids.sort()
	for id in ids.slice(-30):
		var m = JSON.parse_string(FileAccess.get_file_as_string(root.path_join(id).path_join("mission.json")))
		if not m is Dictionary or not m.has_all(["id", "goal", "tasks", "team", "phase", "files", "attach", "progress"]): continue
		if m.phase in ["planning", "briefing", "running"]: m.phase = "paused"
		m.started = 0.0; m.timer = 0.0
		for t in m.tasks: if t.state != "done": t.state = "waiting"
		missions[m.id] = m

func _note(e: Dictionary) -> void:
	## Complete activity history of real work, one line per event.
	if e.simulated or e.type in ["AgentCalled"]: return
	var path := root.path_join("history.jsonl"); var full := ProjectSettings.globalize_path(path); DirAccess.make_dir_recursive_absolute(full.get_base_dir())
	var f := FileAccess.open(path, FileAccess.READ_WRITE) if FileAccess.file_exists(path) else FileAccess.open(path, FileAccess.WRITE)
	if f == null: return
	if f.get_length() > 5_000_000: f.close(); DirAccess.rename_absolute(full, full + ".old"); f = FileAccess.open(path, FileAccess.WRITE)
	f.seek_end(); f.store_line(JSON.stringify({"time": Time.get_datetime_string_from_system(), "type": e.type, "mission": e.mission, "agent": e.agent, "data": e.data}))

func history_text(n: int) -> String:
	var path := root.path_join("history.jsonl"); var out: Array[String] = []
	if FileAccess.file_exists(path): for l in FileAccess.get_file_as_string(path).strip_edges().split("\n").slice(-n):
		var e = JSON.parse_string(l)
		if e is Dictionary: out.append("%s %s %s %s %s" % [e.time, e.mission, e.type, e.agent, str(e.data.get("why", e.data.get("result", e.data.get("task", e.data.get("goal", ""))))).left(140)])
	for m in open_missions(): out.append("PAUSED %s “%s”: %s" % [m.id, m.goal, m.get("note", "")])
	return "\n".join(out) if not out.is_empty() else "There is no history yet"
