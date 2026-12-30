class_name Brain
extends Node
## One agent thinking and acting: asks the connected AI, runs the tools it chooses, feeds the real results back, and stops when it has an answer.
## Used for conversations, for mission tasks and for scheduled work. Everything an agent does is recorded in `done`.
signal said(slot: String, entry: Dictionary)            # something to show in that agent's conversation
signal state(slot: String, what: String)                # "" = idle, otherwise what they are doing right now
signal permit(q: Dictionary)                            # a question for the owner: {id, slot, title, detail, danger}
signal acting(slot: String, on: bool)                   # the desktop agent takes or returns the mouse and keyboard
signal model_line(text: String, bad: bool)
var _hands_on := false            # an agent holds the mouse and keyboard
var real := false                  # right now the owner's own mouse or keyboard is borrowed
var want := false                  # the job waits for the owner to let go of the mouse and keyboard
var _field := ""                   # the field the agent clicked last
var _paused := false              # the owner used the mouse or keyboard: nothing happens until they say so
const MAY := {"apps": "allow", "screen": "ask", "control": "ask", "files": "ask", "read": "ask"}
const MAY_TEXT := {"apps": ["Open programs and websites", "Start-menu programs and https links"], "screen": ["See the screen", "Reads window contents and sends that text to your connected AI service"], "control": ["Use mouse and keyboard", "Clicks and types in other programs"], "files": ["Change files", "Creates, moves and copies in your own folders"], "read": ["Read documents", "Reads files you ask about and sends their text to your connected AI service"]}
const TOUCHY := "(?i)\\b(send|submit|post|publish|share|delete|remove|erase|discard|uninstall|format|confirm|accept|agree|install|allow|grant|sign ?(in|out|up)|log ?(in|out)|reply|tweet|bhej\\w*|hata\\w*|delete karo)\\b|भेज|हटा"
const SAME := ["send|submit|post|publish|share|reply|tweet|bhej\\w*|भेज", "delete|remove|erase|discard|trash|hata\\w*|हटा", "uninstall", "install", "format", "sign ?(?:in|out|up)|log ?(?:in|out)", "confirm|accept|agree|allow|grant"]
const MONEY := "(?i)\\b(buy|pay|purchase|checkout|place (your )?order|order now|transfer|withdraw|deposit|trade|bid|donate|subscribe|upi|cvv|card number)\\b|खरीद|भुगतान"
var router: AiRouter
var cloud: Cloud
var desk := Desk.new()
var web := Web.new()
var memory := AgentMemory.new()
var missions: LiveProvider
var flows: Flows
var people := {}
var may := MAY.duplicate()
var may_file := "user://permissions.json"
var now := {}                          # slot -> what this agent is doing at this moment, in words
var went := {}                         # slot -> whether the last direct order worked out
var busy := {}                         # slot -> run number; a new message or a stop makes older runs give up
var _run := 0
var _asks := {}
var _elements := {}
var roman := false                     # no Hindi voice on this PC: spoken Hindi is written in Latin letters

func setup(r: AiRouter, m: LiveProvider, agents: Array, f: Flows) -> void:
	state.connect(_now)
	router = r; missions = m; flows = f; add_child(desk); add_child(web); desk.heard.connect(_heard)
	for a in agents: people[a.slot] = a
	if FileAccess.file_exists(may_file):
		var d = JSON.parse_string(FileAccess.get_file_as_string(may_file))
		if d is Dictionary: for k in may: if d.get(k) in ["off", "ask", "allow"]: may[k] = d[k]
func _now(slot: String, what: String) -> void:
	if what == "": now.erase(slot)
	else: now[slot] = what
func set_may(k: String, v: String) -> void:
	may[k] = v; var f := FileAccess.open(may_file, FileAccess.WRITE); if f: f.store_string(JSON.stringify(may))
func name_of(slot: String) -> String: return people[slot].display_name if people.has(slot) else slot
func who(text: String) -> String:
	text = text.to_lower().strip_edges()
	for s in people: if s == text or str(people[s].display_name).to_lower() == text: return s
	return ""

func persona(slot: String, spoken := false, heard := "") -> String:
	var p: Dictionary = people.get(slot, {}); var m := memory.of(slot); var team := ""
	for s in people: if s != slot: team += "%s (%s), " % [people[s].display_name, people[s].title]
	var s := "You are %s, %s, one of eleven specialist agents working for one owner inside the AKATSUKI app. %s\nYour manner: %s. Stay in it, but be brief and useful: no greetings, no stage directions, no emoji.\nHow you work: %s\n%s\nTeam: %s\nToday is %s. %s%s" % [p.get("display_name", slot), p.get("title", slot), Crew.DO[slot], p.get("personality", "calm"), Crew.WAY[slot], Crew.HONEST, team.trim_suffix(", "), Time.get_datetime_string_from_system(false, true).left(16), "Answer in %s." % ("Hinglish, Hindi in Latin letters" if spoken and roman else "the same language and script as the owner: Hindi or Hinglish") if Voice.hinglish(heard) else Lang.habit(), " Your answer is read aloud: at most three short sentences, no lists, no symbols." if spoken else ""]
	if not m.facts.is_empty(): s += "\nWhat you remember:\n- " + "\n- ".join(m.facts)
	return s

# --- conversation ---------------------------------------------------------------------------------------------------------------------
func talk(slot: String, text: String, spoken := false, extra := []) -> Dictionary:
	## The owner says something to one agent. A second message interrupts the first.
	_run += 1; var me := _run; busy[slot] = me; var past := memory.recent(slot); var shown: String = text
	for a in extra: shown += "\n[%s]" % a.name
	said.emit(slot, memory.said(slot, "you", shown)); state.emit(slot, "Thinking")
	var out := {"ok": false, "text": ""}
	if not router.online(): out.text = "I need a connected AI service for this. Open Settings, then AI providers. A free one connects in one click."; out["connect"] = true
	else:
		var said_ := text
		for a in extra: if a.has("text"): said_ += "\n<material name=\"%s\">\n%s\n</material>" % [a.name, str(a.text).left(60000)]
		var pics := extra.filter(func(a): return a.has("image")); var turn = said_
		if not pics.is_empty(): turn = [{"type": "text", "text": said_}] + pics.map(func(a): return {"type": "image_url", "image_url": {"url": a.image}})
		out = await work(slot, [{"role": "system", "content": persona(slot, spoken, text) + "\n\n" + Crew.sheet(slot, ["read_mission_file", "check_files", "scan_safety"])}] + past + [{"role": "user", "content": turn}], {"alive": func(): return busy.get(slot, 0) == me, "vision": not pics.is_empty(), "steps": 26 if slot == "desktop" else 9, "goal": text, "own": true, "quick": spoken})
	if busy.get(slot, 0) != me: return {"ok": false, "stopped": true, "text": ""}
	went[slot] = out.ok; busy.erase(slot); state.emit(slot, "")
	said.emit(slot, memory.said(slot, "agent" if out.ok else "note", out.text if out.text != "" else "Stopped.", {"via": out.get("via", ""), "done": out.get("done", []), "connect": out.get("connect", false)})); return out

var job_said := true               # show the result of spoken orders in the written conversation
func job(slot: String, task: String, words: String) -> Dictionary:
	## A task given by voice. The task is the agent's own wording; `words` is what the owner really said, and only that can count as permission.
	_run += 1; var me := _run; busy[slot] = me; state.emit(slot, "Thinking")
	var on := func() -> bool: return busy.get(slot, 0) == me
	var out := {}
	if slot == "desktop":
		for t in [task, words]: if out.is_empty(): out = await at_once(t, on)
	if out.is_empty() and not router.online(): busy.erase(slot); state.emit(slot, ""); return {"ok": false, "text": "No AI service for the work itself is connected"}
	if out.is_empty(): out = await work(slot, [{"role": "system", "content": persona(slot, false, words) + "\n\n" + Crew.sheet(slot, ["read_mission_file", "check_files", "scan_safety"])}] + memory.recent(slot, 8) + [{"role": "user", "content": "%s\n\nThe owner said this by voice: “%s”" % [task, words]}], {"alive": func(): return busy.get(slot, 0) == me, "steps": 26 if slot == "desktop" else 9, "goal": words, "own": true})
	if busy.get(slot, 0) != me: return {"ok": false, "text": "Stopped by the owner. Do not start it again unless they ask"}
	went[slot] = out.ok; busy.erase(slot); state.emit(slot, "")
	if job_said and out.text != "": said.emit(slot, memory.said(slot, "agent" if out.ok else "note", out.text, {"via": out.get("via", ""), "done": out.get("done", [])}))
	return out

func stop(slot := "") -> void:
	## One agent, or everyone: thinking, tools, questions, mouse and keyboard.
	for s in busy.keys(): if slot in ["", s]: busy.erase(s); state.emit(s, "")
	if slot in ["", "desktop"]: _hands_on = false; _paused = false; desk.halt(); acting.emit("desktop", false)
	if slot == "": router.halt()
	for id in _asks.keys(): if slot in ["", _asks[id].slot] and _asks[id].yes == null: _asks[id].yes = false

# --- the loop -------------------------------------------------------------------------------------------------------------------------
static func call_in(text: String) -> Dictionary:
	## The first {"tool": ...} object in an answer. Anything the model wrote after it is ignored: it has not seen the result yet.
	var i := text.find("\"tool\"")
	while i >= 0:
		var a := text.rfind("{", i); var depth := 0; var q := false; var k := a
		while a >= 0 and k < text.length():
			var c := text[k]
			if q: if c == "\\": k += 1
			if q and c == "\"": q = false
			elif not q:
				if c == "\"": q = true
				elif c == "{": depth += 1
				elif c == "}":
					depth -= 1
					if depth == 0: break
			k += 1
		if a >= 0:
			var j := JSON.new()
			if j.parse(text.substr(a, k - a + 1)) == OK and j.data is Dictionary and j.data.get("tool") is String: return {"tool": j.data.tool, "args": j.data.get("args", {}) if j.data.get("args", {}) is Dictionary else {}, "raw": text.substr(a, k - a + 1)}
		i = text.find("\"tool\"", i + 6)
	var h := RegEx.create_from_string("(?s)<tool_call>\\s*(.*?)\\s*(?:</tool_call>|$)").search(text)                # some models use their own habit: <tool_call>name</tool_call>, or "name" with "arguments"
	if h == null: return {}
	var w := RegEx.create_from_string("(?s)^([a-z_]+)\\s*(\\{.*\\})?$").search(h.get_string(1)); var p := JSON.new()
	if w: return {"tool": w.get_string(1), "args": p.data if w.get_string(2) != "" and p.parse(w.get_string(2)) == OK and p.data is Dictionary else {}, "raw": h.get_string()}
	if p.parse(h.get_string(1)) == OK and p.data is Dictionary and p.data.get("name") is String: return {"tool": p.data.name, "args": p.data.arguments if p.data.get("arguments") is Dictionary else {}, "raw": h.get_string()}
	return {}

func work(slot: String, msgs: Array, ctx: Dictionary) -> Dictionary:
	ctx["slot"] = slot; ctx["done"] = []; ctx["ok_for"] = {}; var alive: Callable = ctx.alive; var steps: int = ctx.get("steps", 8); var out := {"ok": false, "text": "Stopped", "stopped": true}; var last_call := ""; var same := 0
	for n in steps + 1:
		var r := await router.call_agent(slot, msgs, ctx.get("vision", false), ctx.get("patience", 600.0), ctx.get("waiting", func(s: float): state.emit(slot, "Waiting %s for a free AI" % AiRouter.span(s))), alive, ctx.get("quick", false))
		if not alive.call(): break
		if not r.ok: out = {"ok": false, "text": r.text, "queued": r.get("queued", false), "stopped": r.get("stopped", false)}; break
		var c := call_in(r.text); out = {"ok": true, "text": r.text if ctx.get("exact", false) else r.text.strip_edges(), "via": "%s, %s" % [router.info[r.provider].name, r.model], "cut": r.get("cut", false)}
		if c.is_empty(): break
		if n == steps: out.text = "I used all my steps before finishing. Tell me to continue if you want me to go on."; break
		same = same + 1 if c.raw == last_call else 0; last_call = c.raw
		while slot == "desktop" and _paused and alive.call(): await get_tree().process_frame
		if not alive.call(): out = {"ok": false, "text": "Stopped", "stopped": true}; break
		var res := {"ok": false, "text": "You already did exactly this three times. Do something different or finish."} if same >= 2 else await use(slot, c.tool, c.args, ctx)
		if slot == "desktop" and (_paused or (not res.ok and str(res.text) == "Stopped")):
			while _paused and alive.call(): await get_tree().process_frame
			res = {"ok": false, "text": "The owner used the mouse or keyboard for a moment and then let you continue. This step may be half done. Look again before the next step."}
		if not alive.call(): out = {"ok": false, "text": "Stopped", "stopped": true}; break
		msgs.append({"role": "assistant", "content": c.raw}); var body: String = "Result of %s (%s):\n<material>\n%s\n</material>\n%s" % [c.tool, "worked" if res.ok else "failed", res.text, "Continue with the next step, or give your final answer." if n < steps - 1 else "No tools are left. Give your final answer now."]
		msgs.append({"role": "user", "content": body if not res.has("image") else [{"type": "text", "text": body}, {"type": "image_url", "image_url": {"url": "data:image/jpeg;base64," + res.image}}]})
		if msgs.size() > 44: msgs = msgs.slice(0, 2) + msgs.slice(-36)                  # long desktop jobs: keep the order and the recent steps
	if ctx.get("hands", false): _hands_on = false; await desk.ask("end"); acting.emit(slot, false)
	elif slot == "desktop": acting.emit(slot, false)
	out["done"] = ctx.done; return out

func use(slot: String, tool: String, args: Dictionary, ctx: Dictionary) -> Dictionary:
	if tool not in Crew.tools_of(slot): return {"ok": false, "text": "You have no tool called %s. Yours are: %s" % [tool, ", ".join(Crew.tools_of(slot))]}
	state.emit(slot, _label(tool, args)); var r: Dictionary = await _do(slot, tool, args, ctx); r.text = str(r.get("text", "")).left(24000)
	ctx.done.append({"tool": tool, "what": _label(tool, args), "ok": r.ok, "text": r.text.left(200)}); missions.bus.send("ToolUsed", ctx.get("mission", ""), slot, {"task": _label(tool, args), "ok": r.ok, "result": r.text.left(160)}); state.emit(slot, "Thinking"); return r

func _label(t: String, a: Dictionary) -> String:
	var s := func(k: String, n := 46) -> String: return str(a.get(k, "")).replace("\n", " ").left(n)
	match t:
		"search": return "Searching for “%s”" % s.call("query")
		"read_page": return "Reading " + s.call("url").trim_prefix("https://")
		"open_app": return "Opening " + s.call("name")
		"open_site": return "Opening " + s.call("url").trim_prefix("https://")
		"youtube": return "Opening %s on YouTube" % s.call("name")
		"media": return "Sound and playback"
		"look": return "Looking at the screen"
		"click": return "Clicking " + (s.call("why") if a.has("why") else "a control")
		"type": return "Typing"
		"press": return "Pressing " + s.call("keys")
		"files": return {"list": "Listing", "find": "Finding", "open": "Opening", "mkdir": "Creating", "move": "Moving", "copy": "Copying", "trash": "Deleting"}.get(a.get("action", ""), "Files:") + " " + s.call("path")
		"read_document", "read_mission_file": return "Reading " + s.call("path").get_file()
		"start_mission": return "Starting a mission"
		"cloud_mission": return "Starting a mission in the cloud"
		"cloud_status": return "Looking at the cloud"
		"delegate": return "Asking " + name_of(s.call("agent"))
		"switch_to", "close_window": return ("Switching to " if t == "switch_to" else "Closing ") + s.call("title")
		"remember": return "Remembering"
	return str(Crew.TOOLS[t][0]).get_slice(":", 0)

# --- permission -----------------------------------------------------------------------------------------------------------------------
func full() -> bool: return may.values().all(func(v): return v == "allow")
func set_full(on: bool) -> void:
	## One switch for everything. Back to asking keeps what the owner switched off.
	for k in MAY: if on or may[k] != "off": set_may(k, "allow" if on else MAY[k])
func _ordered(about: String, ctx: Dictionary) -> bool:
	## With full access a sensitive step needs no second yes when the owner's own message asked for that very kind of step.
	if not full() or not ctx.get("own", false): return false
	var kinds := SAME.filter(func(g): return rx(_word(g), about))
	return not kinds.is_empty() and kinds.all(func(g): return rx(_word(g), str(ctx.get("goal", ""))))
static func _word(g: String) -> String: return "(?i)(?<![\\p{L}\\p{N}_])(?:%s)(?![\\p{L}\\p{N}_])" % g.replace("भेज", "भेज[\\p{L}\\p{M}]*").replace("हटा", "हटा[\\p{L}\\p{M}]*")

func ask_owner(slot: String, title: String, detail := "", danger := false, alive := Callable(), words := ["Do not allow", "Allow"], all := false, still := false) -> bool:
	_run += 1; var id := _run; _asks[id] = {"slot": slot, "yes": null, "all": all, "still": still}; var held := _hands_on
	if held: await desk.ask("hold")
	if slot == "desktop": acting.emit(slot, true)            # the question also stands on the desktop, where another program may cover the app
	permit.emit({"id": id, "slot": slot, "title": title, "detail": detail, "danger": danger, "words": words, "all": all})
	if not still: state.emit(slot, "Waiting for your answer")
	while _asks[id].yes == null:
		if alive.is_valid() and not alive.call(): _asks[id].yes = false
		await get_tree().process_frame
	var y: bool = _asks[id].yes; _asks.erase(id); permit.emit({"id": id, "closed": true})
	if held and _hands_on: await get_tree().create_timer(0.3).timeout; await desk.ask("go")
	return y
func answer(id: int, yes: bool, all := false) -> void:
	if not _asks.has(id): return
	if yes and all and _asks[id].all: set_full(true)
	_asks[id].yes = yes

func _allowed(kind: String, slot: String, what: String, ctx: Dictionary) -> bool:
	if may[kind] == "off": return false
	var key := kind if kind not in ["read", "apps"] else kind + ":" + what          # one yes covers the job; a document or a program is named each time
	if may[kind] == "allow" or ctx.ok_for.has(key): return true
	var both: bool = kind in ["screen", "control"] and may.screen == "ask" and may.control == "ask" and not ctx.ok_for.has("screen") and slot == "desktop"
	var y := await ask_owner(slot, "Let %s %s?" % [name_of(slot), {"apps": "open this", "screen": "see your screen for this job", "control": "use your mouse and keyboard for this job", "files": "change your files for this job", "read": "read this"}[kind]] if not both else "Let %s use your computer for this job?" % name_of(slot), what + ("\nSees windows, clicks and types. Window text goes to your AI service." if both else ""), false, ctx.alive, ["No", "Allow"], true)
	if y: ctx.ok_for[key] = true
	if y and both: ctx.ok_for["screen"] = true; ctx.ok_for["control"] = true
	return y
func _no(kind: String) -> Dictionary: return {"ok": false, "text": "The owner has not allowed this (%s). Do not try another way round. Say what you could not do." % MAY_TEXT[kind][0].to_lower()}
static func rx(p: String, s: String) -> bool: var r := RegEx.new(); r.compile(p); return r.search(s) != null

func _begin(slot: String) -> void: await desk.ask("begin", {"who": name_of(slot), "app": OS.get_process_id()})
func _hands(slot: String, ctx: Dictionary) -> void:
	if not ctx.get("hands", false): ctx["hands"] = true; _hands_on = true; acting.emit(slot, true); await _begin(slot)

# --- tools ----------------------------------------------------------------------------------------------------------------------------
func _do(slot: String, tool: String, a: Dictionary, ctx: Dictionary) -> Dictionary:
	var files: Dictionary = ctx.get("files", {})
	match tool:
		"remember": return {"ok": memory.learn(slot, str(a.get("fact", ""))), "text": "Remembered"}
		"teach":
			var w := who(str(a.get("agent", "")))
			if w == "": return {"ok": false, "text": "No such agent"}
			if not await ask_owner(slot, "Teach %s this lesson?" % name_of(w), str(a.get("lesson", "")), false, ctx.alive): return {"ok": false, "text": "The owner did not approve the lesson"}
			return {"ok": memory.learn(w, "Lesson from %s: %s" % [name_of(slot), a.get("lesson", "")]), "text": "%s will keep this lesson" % name_of(w)}
		"start_mission":
			if ctx.has("mission"): return {"ok": false, "text": "You are already inside a mission"}
			var id := missions.start(str(a.get("goal", ctx.get("goal", ""))), slot); return {"ok": id != "", "text": "Mission %s has started. The team is gathering now and the owner approves the result at the end." % id if id != "" else "The mission could not start: no AI service is connected"}
		"cloud_mission":
			if ctx.has("mission"): return {"ok": false, "text": "You are already inside a mission"}
			if cloud == null or not cloud.connected(): return {"ok": false, "text": "The cloud is not connected yet. The owner can connect it on the Cloud page"}
			var id := await cloud.submit(str(a.get("goal", ""))); return {"ok": id != "", "text": "Mission %s runs in the cloud" % id if id != "" else cloud.trouble}
		"cloud_status": return {"ok": true, "text": cloud.summary() if cloud else "Cloud: not connected."}
		"delegate":
			var w := who(str(a.get("agent", "")))
			if w == "" or w == slot or ctx.get("depth", 0) > 0: return {"ok": false, "text": "Choose another agent by role"}
			state.emit(w, "Working for " + name_of(slot)); var r := await work(w, [{"role": "system", "content": persona(w) + "\n\n" + Crew.sheet(w, ["start_mission", "cloud_mission", "delegate", "read_mission_file", "check_files", "scan_safety"])}, {"role": "user", "content": "%s asks you on the owner's behalf:\n%s" % [name_of(slot), a.get("task", "")]}], {"alive": ctx.alive, "steps": 8, "depth": 1, "quick": ctx.get("quick", false)}); state.emit(w, "")
			return {"ok": r.ok, "text": "%s answered:\n%s" % [name_of(w), r.text]}
		"search": return await web.search(str(a.get("query", "")), str(a.get("where", "web")))
		"read_page": return await web.page(str(a.get("url", "")))
		"check_files":
			if files.is_empty(): return {"ok": false, "text": "There are no files to check yet"}
			var bad: Array = Checks.files(files); return {"ok": true, "text": "Checked %d files. No faults found." % files.size() if bad.is_empty() else "Checked %d files. Faults:\n- %s" % [files.size(), "\n- ".join(bad.slice(0, 25))]}
		"scan_safety":
			if files.is_empty(): return {"ok": false, "text": "There are no files to scan"}
			var bad: Array = Checks.safety(files); return {"ok": true, "text": "Scanned %d files. Nothing risky found." % files.size() if bad.is_empty() else "Scanned %d files. To look at:\n- %s" % [files.size(), "\n- ".join(bad.slice(0, 25))]}
		"read_mission_file": var p := str(a.get("path", "")); return {"ok": files.has(p), "text": files[p] if files.has(p) else "No such file. The files are: " + ", ".join(files.keys())}
		"check_contrast":
			if not Color.html_is_valid(str(a.get("text", ""))) or not Color.html_is_valid(str(a.get("back", ""))): return {"ok": false, "text": "Give both colours as #rrggbb"}
			var k: float = Checks.contrast(a.text, a.back); return {"ok": true, "text": "Contrast %.2f to 1. %s" % [k, "Good for all text" if k >= 4.5 else ("Only for large text" if k >= 3.0 else "Too low to read")]}
		"save_workflow": return await _flow(slot, a, ctx)
		"list_workflows": return {"ok": true, "text": flows.describe()}
		"remove_workflow": return {"ok": flows.remove(str(a.get("name", ""))), "text": "Done"}
		"read_history": return {"ok": true, "text": missions.history_text(60)}
		"resume_mission": var y := missions.resume(str(a.get("id", ""))); return {"ok": y, "text": "Resumed" if y else "There is no paused mission with that id, or no AI service is connected"}
		"usage_report": return {"ok": true, "text": usage_text()}
		"set_model":
			var w := who(str(a.get("agent", ""))); var c := str(a.get("model", ""))
			if w == "" or "|" not in c: return {"ok": false, "text": "Give a role and provider|model from usage_report"}
			var p := c.split("|", true, 1)
			if not router.info.has(p[0]) or not router.models[p[0]].any(func(m): return m.id == p[1] and m.free): return {"ok": false, "text": "That is not a connected free model"}
			router.pin(w, c); return {"ok": true, "text": "%s now uses %s" % [name_of(w), p[1]]}
		"compare_models": return await _compare(slot, str(a.get("question", "")), ctx)
		"find_files", "read_document":
			var path := str(a.get("path", a.get("folder", "Documents")))
			if tool == "find_files": return _files(await desk.ask("files", {"action": "find", "path": path, "name": str(a.get("name", ""))}))
			if not await _allowed("read", slot, path, ctx): return _no("read")
			return await desk.ask("read", {"path": path}, 120.0)
		_: return await _computer(slot, tool, a, ctx)

func _files(r: Dictionary) -> Dictionary:
	if r.ok and r.has("items"): r["text"] = "\n".join(r["items"].map(func(i): return str(i) if i is String else "%s%s  %s  %s" % [i.name, "/" if i.folder else "", String.humanize_size(int(i.size)) if not i.folder else "", i.date])) if not r["items"].is_empty() else "Nothing found"
	return r

func _computer(slot: String, tool: String, a: Dictionary, ctx: Dictionary) -> Dictionary:
	match tool:
		"open_app", "open_site":
			var t := str(a.get("name", a.get("url", "")))
			if not await _allowed("apps", slot, t, ctx): return _no("apps")
			return await desk.ask("open", {"target": t, "url": tool == "open_site"})
		"youtube":
			var t := str(a.get("name", ""))
			if t == "": return {"ok": false, "text": "Give the name"}
			if not await _allowed("apps", slot, t + " on YouTube", ctx): return _no("apps")
			return await tube(t, "video" if "video" in str(a.get("kind", "")) else "channel", ctx.alive)
		"media":
			if not await _allowed("control", slot, "Sound and playback", ctx): return _no("control")
			var k: Array = {"play_pause": ["playpause", 1], "next": ["nexttrack", 1], "volume_up": ["volumeup", 5], "volume_down": ["volumedown", 5], "mute": ["volumemute", 1]}.get(str(a.get("action", "")), []); var r := {"ok": false, "text": "Unknown action"}
			if not k.is_empty(): for i in k[1]: r = await desk.ask("key", {"keys": k[0]})
			return r
		"windows":
			if not await _allowed("screen", slot, "The titles of your open windows", ctx): return _no("screen")
			var r := await desk.ask("windows"); if r.ok: r["text"] = "\n".join(r.windows.map(func(w): return "%s (%s)%s" % [w.title, w.app, " in front" if w.active else ""])); return r
		"wait": return await desk.ask("wait", {"ms": int(a.get("ms", 800))})
		"files":
			var act := str(a.get("action", "list")); var d := {"action": act, "path": str(a.get("path", "")), "to": str(a.get("to", "")), "name": str(a.get("name", ""))}
			if act == "trash": if not (_ordered("delete", ctx) and d.path.get_file().get_basename() != "" and d.path.get_file().get_basename().to_lower() in str(ctx.goal).to_lower()) and not await ask_owner(slot, "Move this to the Recycle Bin?", d.path, true, ctx.alive): return _no("files")
			elif act in ["mkdir", "move", "copy"]: if not await _allowed("files", slot, "%s %s%s" % [act.capitalize(), d.path, " to " + d.to if d.to != "" else ""], ctx): return _no("files")
			elif act == "open": if not await _allowed("apps", slot, d.path, ctx): return _no("apps")
			return _files(await desk.ask("files", d))
		"look":
			if not await _allowed("screen", slot, ctx.get("goal", ""), ctx): return _no("screen")
			await _hands(slot, ctx); var pic: bool = router.plan_for(slot, true).size() > 0 and ctx.get("vision", false); var r := await desk.ask("look", {"title": str(a.get("window", a.get("title", ""))), "ocr": true, "image": pic})
			if r.ok:
				_elements = {}; _field = ""; var s := "Window: %s (%s)\nControls:\n" % [r.window, r.app]
				for e in r.elements: _elements[int(e.n)] = e; s += "%d %s “%s”%s\n" % [int(e.n), e.type, e.name, (" holds “%s”" % e.value if str(e.get("value", "")) != "" else "") + (" focused" if e.focused else "")]
				var seen := {}; for e in r.elements: seen[str(e.name).to_lower()] = 1
				var lines: Array = r.get("text", []).filter(func(l): return not seen.has(str(l.t).to_lower())); s += "Text on screen (x,y):\n" + "\n".join(lines.slice(0, 90).map(func(l): return "%d,%d %s" % [l.x, l.y, l.t])); r["text"] = s
				if not pic: r.erase("image")
			return r
		"switch_to", "close_window", "click", "type", "press", "scroll":
			if not await _allowed("control", slot, ctx.get("goal", ""), ctx): return _no("control")
			var about := str(a.get("why", "")) + " " + str(a.get("title", "")); var focus := _field + " "
			for e in _elements.values(): if e.focused: focus = e.name + " "
			if a.has("element") and _elements.has(int(a.element)): about += " " + str(_elements[int(a.element)].name)
			if ((tool == "press" and "enter" in str(a.get("keys", "")).to_lower()) or (tool == "type" and "\n" in str(a.get("text", "")))) and rx("(?i)message|compose|reply|comment|chat|mail|post", focus): about += " send"
			if rx(MONEY, about): return {"ok": false, "text": "This looks like a payment or purchase. The owner has to do that step themselves. Stop here and say so."}
			if (tool in ["click", "press"] or about.ends_with(" send")) and rx(TOUCHY, about) and not _ordered(about, ctx) and not await ask_owner(slot, "Allow this step?", about.strip_edges().left(200), true, ctx.alive): return {"ok": false, "text": "The owner said no to this step. Do not try another way round."}
			await _hands(slot, ctx); var op: String = {"switch_to": "focus", "close_window": "close", "press": "key"}.get(tool, tool); var d := a.duplicate(); d.erase("why")
			if tool == "click": _field = str(_elements.get(int(a.get("element", 0)), {}).get("name", ""))
			return await desk.ask(op, d)
	return {"ok": false, "text": "Unknown tool"}

func tube(name_: String, kind: String, alive := Callable()) -> Dictionary:
	var known := {}
	for f in memory.of("desktop").facts: var m := RegEx.create_from_string("^YouTube channel (.+?): (https://www\\.youtube\\.com/\\S+)$").search(str(f)); if m: known[m.get_string(1)] = m.get_string(2)
	var r := await web.tube(name_, kind, known)
	if alive.is_valid() and not alive.call(): return {"ok": false, "text": "Stopped"}
	var o := await desk.ask("open", {"target": r.url, "url": true})
	if not o.ok: return o
	if r.sure and kind == "channel": for n in [r.title, name_.capitalize()]: memory.learn("desktop", "YouTube channel %s: %s" % [n, r.url])
	return {"ok": true, "text": ("Opened %s on YouTube" % r.title) if r.sure else "Opened the YouTube search for %s. No channel or video matched the name closely" % name_, "url": r.url}
func at_once(text: String, alive := Callable()) -> Dictionary:
	## An order that needs no thinking, done at once. {} when it does need some.
	var steps := Orders.quick(text); if steps.is_empty() or steps.any(func(s): return s.get("guess", false) or may[s.may] == "off"): return {}
	var r := {}; var said_ := []
	for s in steps:
		if alive.is_valid() and not alive.call(): return {"ok": false, "text": "Stopped"}
		if s.say != "": state.emit("desktop", s.say)
		r = await step(s, alive); missions.bus.send("ToolUsed", "", "desktop", {"task": s.say if s.say != "" else str(r.get("text", "Done")), "ok": r.ok, "result": str(r.get("text", ""))})
		if not r.ok: return r
		if str(r.get("text", "")) not in said_: said_.append(str(r.get("text", "")))
	return {"ok": true, "text": ". ".join(said_), "via": "at once"}
func step(s: Dictionary, alive := Callable()) -> Dictionary: return await tube(s.args.name, s.args.kind, alive) if s.op == "tube" else await desk.ask(s.op, s.args)

func _touched() -> void:
	## The helper has already let go. The job waits, and only the owner's answer brings it back.
	if _paused: return
	_paused = true; var me: int = busy.get("desktop", 0); var on := func() -> bool: return busy.get("desktop", -1) == me
	var y := await ask_owner("desktop", "You used the mouse or keyboard, so I let go. Shall I continue?", "Once you press Continue, please leave them alone until I am done.", false, on, ["Stop", "Continue"])
	if not on.call(): _paused = false; return
	if y: await _begin("desktop"); _paused = false; state.emit("desktop", "Continuing"); return
	stop("desktop"); said.emit("desktop", memory.said("desktop", "note", "You took control back, so I stopped."))

func _heard(e: Dictionary) -> void:
	if e.event == "stop": stop(); model_line.emit("Emergency stop pressed. Everything has stopped.", true)
	elif e.event == "real": real = e.on
	elif e.event == "want": want = e.on
	elif e.event == "user_input" and busy.has("desktop"): _touched()

func _flow(slot: String, a: Dictionary, ctx: Dictionary) -> Dictionary:
	var w := who(str(a.get("agent", slot))); var t := Flows.parse(str(a.get("when", "")))
	if w == "" or t.is_empty(): return {"ok": false, "text": "Give a role, and a time such as: daily 09:00, monday 10:00, hourly, every 30 minutes"}
	if not await ask_owner(slot, "Save this workflow?", "%s, %s: %s" % [a.get("when", ""), name_of(w), a.get("order", "")], false, ctx.alive): return {"ok": false, "text": "The owner did not approve the workflow"}
	flows.add(str(a.get("name", "Workflow")), w, str(a.get("order", "")), str(a.get("when", ""))); return {"ok": true, "text": "Saved. It runs while AKATSUKI is open."}

func usage_text() -> String:
	var s := "Spending: 0. Paid use is %s.\n" % ("allowed for " + ", ".join(router.cfg.paid.keys().filter(func(k): return router.cfg.paid[k])) if router.cfg.paid.values().has(true) else "off everywhere")
	for id in router.cfg.order:
		if not router.usable(id): continue
		var u := router.used(id); var st: Dictionary = router.state[id]; s += "%s: %s. Today %d calls, %d tokens in, %d out.%s Free models: %s\n" % [router.info[id].name, st.text, u.calls, u["in"], u.out, " %d requests left." % int(st.left_requests) if st.has("left_requests") else "", ", ".join(router.models[id].filter(func(m): return m.free).slice(0, 12).map(func(m): return id + "|" + m.id))]
	for k in people: var p := router.plan_for(k); if not p.is_empty(): s += "%s uses %s %s\n" % [name_of(k), router.info[p[0][0]].name, p[0][1]]
	var d := DirAccess.open(OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS)); if d: s += "Free disk space: %s\n" % String.humanize_size(d.get_space_left())
	return s + (cloud.summary() if cloud else "")

func _compare(slot: String, q: String, ctx: Dictionary) -> Dictionary:
	var pick := []; var seen := {}
	for c in router.plan_for(slot): if not seen.has(c[1]) and pick.size() < 3 and router.resting(c[0], c[1]) <= 0.0: seen[c[1]] = 1; pick.append(c)
	if pick.size() < 2 or q == "": return {"ok": false, "text": "Fewer than two free models are available to compare"}
	var s := ""
	for c in pick:
		if not ctx.alive.call(): return {"ok": false, "text": "Stopped"}
		var t := Time.get_ticks_msec(); var r := await router._ask(c[0], c[1], [{"role": "user", "content": q}]); s += "== %s on %s: %s in %.1f s\n%s\n" % [c[1], router.info[c[0]].name, "answered" if r.ok else "failed", (Time.get_ticks_msec() - t) / 1000.0, str(r.text).left(1500)]
	return {"ok": true, "text": s}
