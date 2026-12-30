class_name LiveTalk
extends Node
## A real conversation by voice: the microphone streams out, the agent's own voice streams back, the owner can speak over it, and the agent
## starts real work with the same tools and the same permissions as in a written conversation. The work goes on when the talk is over.
signal ended(why: String, bad: bool)
const DATA := "res://data/voices.json"
const FAST := ["youtube", "media", "open_app", "open_site", "windows", "switch_to", "close_window", "cloud_status", "list_workflows", "search", "check_contrast"]      # quick enough to wait for while talking
const REST := 90.0                # seconds of silence after which the line is closed, to save the free allowance
var voice: Voice
var brain: Brain
var front: Front
var cat := {}
var on := false
var slot := ""
var mute := false                 # microphone
var quiet := false                # loudspeaker
var link: LiveLink
var url := ""                     # tests only: a stand-in service on this computer
var jobs := {}                    # call id -> what is being done
var words := ""                   # what the owner is saying now
var reply := ""
var out := PackedByteArray()      # spoken sound that has not been played yet
var played := 0.0                 # seconds of speech played, for tests
var _model := 0
var _player: AudioStreamPlayer
var _play: AudioStreamGeneratorPlayback
var _ear := PackedFloat32Array()
var _held: Array[PackedByteArray] = []
var _pos := 0.0
var _last := 0.0
var _loud := 0.0                  # how loud the agent was in the last half second
var _leak := 0.25                 # how much of that the microphone picks up
var _floor := 0.004
var _over := 0.0
var _open := false                # the owner is speaking over the answer
var _rest := 0.0
var _tries := 0
var _wait := -1.0
var _tail := 0.0
var _cut := false                 # sound of an answer that was interrupted is thrown away
var _goal := ""                   # the owner's own last words, which decide what is permitted without a second question
var _told := ""                   # the agent's last words, to recognise an echo

func setup(v: Voice, b: Brain, f: Front) -> void:
	voice = v; brain = b; front = f; cat = JSON.parse_string(FileAccess.get_file_as_string(DATA)); _leak = float(v.cfg.leak)
	_player = AudioStreamPlayer.new(); var g := AudioStreamGenerator.new(); g.mix_rate = 24000; g.buffer_length = 0.35; _player.stream = g; add_child(_player)

func service() -> Dictionary: return cat.providers[0]
func can() -> bool:
	## A connected service with live speech that the owner has switched on. Nothing here ever turns on paid use.
	var r := brain.router; var id: String = service().id
	return voice.cfg.live != "off" and r.keys.has(id) and r.cfg.on.get(id, true) and r.info[id].free == "yes" and not r.cool.get("live", 0.0) > r.now()
func voice_of(s: String) -> String:
	var v := str(voice.cfg.voices.get(s, "")); return v if service().voices.has(v) else str(service().agents.get(s, "Charon"))
func _spec(s: String, system: String, tools: Array) -> Dictionary:
	var p := service(); return {"url": url if url != "" else p.url, "model": p.models[_model], "key": brain.router.keys.get(p.id, ""), "voice": voice_of(s), "system": system, "tools": tools, "language": _lang(s)}
func _lang(s: String) -> String:
	## "auto" looks at how the owner writes and speaks to this agent. The voice then has the right accent; the words follow the owner anyway.
	if voice.cfg.language != "auto": return voice.cfg.language
	for e in brain.memory.of(s).talk.slice(-8): if e.who == "you" and Voice.hinglish(str(e.text)): return "hi-IN"
	return "hi-IN" if OS.get_locale().ends_with("_IN") or Lang.code.begins_with("hi") else ""

# --- the conversation -----------------------------------------------------------------------------------------------------------------
func start(who: String) -> void:
	if on: stop()
	on = true; slot = who if who != "" else "command"; words = ""; reply = ""; _goal = ""; _told = ""; _tries = 0; _model = 0; mute = false; _reset(); _connect(""); front.focus.emit(slot)
func _reset() -> void:
	out = PackedByteArray(); _held.clear(); _ear = PackedFloat32Array(); _open = false; _over = 0.0; _rest = 0.0; _loud = 0.0; _wait = -1.0; _cut = false; _tail = 0.0
func _connect(handle: String) -> void:
	if link: link.close()
	link = LiveLink.Gemini.new(); link.handle = handle; var me := link
	link.opened.connect(func(): if me == link: _tries = 0; _rest = 0.0; brain.router._use(service().id, 1, 0, 0))
	link.sound.connect(func(b): if me == link: _sound(b)); link.heard.connect(func(t): if me == link: _heard(t)); link.said.connect(func(t): if me == link: _said(t)); link.cut.connect(func(): if me == link: _hush())
	link.turn_over.connect(func(): if me == link: _turn()); link.call.connect(func(i, n, a): if me == link: _call(i, n, a)); link.lost.connect(func(c, w): if me == link: _lost(c, w)); voice._set_mode("connecting"); voice.slot = slot; voice.caption = ""
	if not link.open(_spec(slot, _system(slot), tools(slot))): _fail("The live voice service cannot be reached.")

func stop() -> void:
	## Ends the talk. Work that was started goes on and answers in the conversation.
	if not on: return
	_keep(); on = false
	if link: brain.router._use(service().id, 0, link.used_in, link.used_out); link.close(); link = null
	_reset(); _player.stop(); _play = null; voice.put("leak", snappedf(_leak, 0.01)); voice.slot = ""; voice.caption = ""

func _fail(why: String, rest := 0.0) -> void:
	if rest > 0.0: brain.router.cool["live"] = brain.router.now() + rest
	stop(); ended.emit(why, true)
func _lost(code: int, why: String) -> void:
	print("LIVE line closed: %d %s" % [code, why.left(160)]); var w := why.to_lower()
	if code == 1012: _keep(); _connect(link.handle); return
	if "api key" in w or "permission" in w or "unregistered" in w: _fail("Google did not accept the Gemini key for live voice. Check it in Settings, AI providers.", 600.0); return
	if "quota" in w or "exhausted" in w or "rate" in w: _fail("The free live voice allowance is used up for now. Speaking goes on the simple way until it is back.", 1800.0); return
	if _model + 1 < service().models.size() and ("not found" in w or "not supported" in w or "unsupported" in w): _model += 1; _connect(""); return
	_tries += 1
	if _tries > 3: _fail("The live voice line dropped%s." % (": " + why.left(120) if why != "" else ""), 60.0)
	else: _wait = 0.4 * pow(2.0, _tries)

func _system(s: String) -> String:
	var t := brain.persona(s, true, "").replace(" " + Lang.habit(), "").replace(" Answer in Hinglish, Hindi in Latin letters.", ""); var past := ""
	for e in brain.memory.recent(s, 12): past += "%s: %s\n" % ["Owner" if e.role == "user" else "You", str(e.content).replace("\n", " ").left(320)]
	return t + "\n\nThis is a live voice conversation. %s Always speak the language the owner is speaking right now, Hindi, English, a mix of both or any other, and change with them. Talk like a person: one to three short sentences, then let the owner speak. If you did not understand, ask.\nWhen the owner wants something done, say in a few words that you are on it and call the tool at once. do_work is for your own work: reading documents, research, writing, using the computer. start_mission is for websites, apps, reports and anything that ends in files. Opening programs, sites, YouTube channels or videos, and sound: call youtube, open_app, open_site or media yourself, never do_work, because they finish at once. When the owner wants something to stop, call stop_work first and speak afterwards. Never say that something is stopped without that call. Work runs in the background and its result reaches you as the tool's answer: then tell the owner the outcome, honestly, including failure. Never claim a result before it arrived. If the owner wants to speak with another agent, call hand_over.%s" % [cat.manner.get(s, ""), "\n\nRecord of your earlier conversation, for memory only:\n" + past if past != "" else ""]

# --- tools ----------------------------------------------------------------------------------------------------------------------------
static func _fn(n: String, what: String, args := {}, must := []) -> Dictionary:
	var d := {"name": n, "description": what, "behavior": "NON_BLOCKING"}; var p := {}
	for k in args: p[k] = {"type": "STRING", "description": args[k]}
	if not p.is_empty(): d["parameters"] = {"type": "OBJECT", "properties": p, "required": must}
	return d
func tools(s: String) -> Array:
	var t := [_fn("do_work", "Do a piece of real work with all your own tools, in the background. You receive the real result when it is finished.", {"task": "The complete task in the owner's words, with every detail they gave"}, ["task"]),
		_fn("start_mission", "Start a team mission that produces files. The owner approves the result before anything is saved.", {"goal": "The complete goal"}, ["goal"]),
		_fn("mission_status", "The real state of all missions and of the work in progress"), _fn("mission_control", "Pause, continue or stop a mission", {"action": "pause, resume or stop", "id": "Mission id from mission_status, empty for the newest"}, ["action"]),
		_fn("hand_over", "Let the owner speak with another agent from now on", {"agent": ", ".join(brain.people.keys().map(func(k): return "%s (%s)" % [k, brain.name_of(k)]))}, ["agent"]), _fn("stop_work", "Stop work that is going on. Call it at once whenever the owner wants you or somebody to stop, wait or leave it, in whatever words and language", {"who": "me, or all for everybody"}), _fn("remember", "Keep a lasting fact about the owner or the work", {"fact": "The fact"}, ["fact"]), _fn("end_talk", "End the conversation when the owner says goodbye")]
	for n in Crew.HAS[s]:
		if n not in FAST: continue
		var a := {}
		for k in Crew.TOOLS[n][1]: a[k] = str(Crew.TOOLS[n][1][k])
		t.append(_fn(n, Crew.TOOLS[n][0], a, a.keys().slice(0, 1)))
	return t

func _call(id: String, n: String, a: Dictionary) -> void:
	var s := slot; var line := link; jobs[id] = str(a.get("task", a.get("goal", n))); _rest = 0.0; _keep_words(); var r := {"ok": false, "text": "Unknown tool"}
	match n:
		"do_work":
			brain.job_said = voice.cfg.transcripts; r = await brain.job(s, str(a.get("task", "")), _goal)
		"start_mission":
			var m := brain.missions.start(str(a.get("goal", "")), s); r = {"ok": m != "", "text": "Mission %s has started. The team plans it now, and the owner approves the result at the end." % m if m != "" else "It could not start: no AI service is connected"}
			if m != "": front.started.emit(m)
		"mission_status": r = {"ok": true, "text": status()}
		"mission_control": r = _control(str(a.get("action", "")), str(a.get("id", "")))
		"hand_over":
			var w := brain.who(str(a.get("agent", "")).get_slice(" (", 0))
			if w == "" or w == s: r.text = "Choose another agent"
			else: jobs.erase(id); _keep(); _go.call_deferred(w); return
		"end_talk": jobs.erase(id); _bye(); return
		"stop_work": front.stop("" if "all" in str(a.get("who", "")).to_lower() else s, true); r = {"ok": true, "text": "Stopped. Nothing goes on"}
		_: r = await brain.use(s, n, a, {"slot": s, "done": [], "ok_for": {}, "alive": func(): return true, "goal": _goal, "own": true}); brain.state.emit(s, "")
	jobs.erase(id)
	if on and line == link: line.answer(id, n, {"worked": r.ok, "result": str(r.text).left(6000)}, false)
	elif on and slot == s and link: link.tell("[The work “%s” has ended. %s: %s]" % [str(a.get("task", n)).left(120), "Result" if r.ok else "It failed", str(r.text).left(3000)])       # the line was renewed in between

func _go(w: String) -> void: if on: start(w)
func _bye() -> void:
	while on and (not out.is_empty() or _tail > 0.0): await get_tree().process_frame
	if on: stop(); ended.emit("", false)
func status() -> String:
	var s := ""
	for m in brain.missions.missions.values().slice(-6): s += "%s: “%s” is %s.\n" % [m.id, str(m.goal).left(90), m.phase]
	for k in brain.busy: s += "%s is working on a direct order.\n" % brain.name_of(k)
	return s if s != "" else "No missions and no work in progress."
func _control(act: String, id: String) -> Dictionary:
	var all: Array = brain.missions.missions.values().filter(func(m): return m.phase not in ["done", "cancelled"]); if id == "" and not all.is_empty(): id = all[-1].id
	if not brain.missions.missions.has(id): return {"ok": false, "text": "There is no such running mission"}
	match act.to_lower():
		"pause": brain.missions.pause(id)
		"resume", "continue": return {"ok": brain.missions.resume(id), "text": "Resumed, if it was paused"}
		"stop", "cancel": brain.missions.cancel(id)
		_: return {"ok": false, "text": "Say pause, resume or stop"}
	return {"ok": true, "text": "Done: " + act}

# --- what is said ---------------------------------------------------------------------------------------------------------------------
func _heard(t: String) -> void:
	if t == "": return
	if reply != "": _keep()
	words = LiveLink.join(words, t); _goal = words; voice.caption = words.strip_edges(); _rest = 0.0; voice.changed.emit()
	_halt = 0.45 if _stopping() != "" else -1.0            # a moment later, when no more words followed: “stop” may go on as “stop the music”
func _stopping() -> String: var w := Orders.split(words, front.called); return Orders.halt(w.rest if w.slot != "" else words)
var _halt := -1.0
func _stop_now() -> void:
	## Here and at once, whatever the service on the line makes of it. The talk itself goes on.
	var h := _stopping(); _halt = -1.0
	if h == "": return
	var w := Orders.split(words, front.called); var who: String = w.slot if w.slot != "" else slot
	_keep_words()                             # what is said next is a new sentence
	_hush(); jobs.clear(); front.stop("" if h == "all" else who, true)
func _said(t: String) -> void: reply = LiveLink.join(reply, t); voice.caption = reply.strip_edges().right(160)
func _turn() -> void:
	if _halt > 0.0: _stop_now()
	_cut = false; _keep()
func _keep() -> void:
	## Each finished exchange goes into this agent's own conversation, unless the owner switched transcripts off.
	_keep_words()
	if voice.cfg.transcripts:
		if reply.strip_edges() != "": brain.said.emit(slot, brain.memory.said(slot, "agent", reply.strip_edges(), {"voice": true, "via": "Live voice, " + voice_of(slot)}))
	if reply != "": _told = reply
	reply = ""
func _keep_words() -> void:
	if voice.cfg.transcripts and words.strip_edges() != "": brain.said.emit(slot, brain.memory.said(slot, "you", words.strip_edges(), {"voice": true}))
	words = ""

# --- sound out ------------------------------------------------------------------------------------------------------------------------
func _sound(b: PackedByteArray) -> void: if not _cut: out.append_array(b); _rest = 0.0
func _hush() -> void: out = PackedByteArray(); _player.stop(); _play = null; _tail = 0.0; _loud = 0.0; _cut = false
func talking() -> bool: return not out.is_empty() or _tail > 0.0
func _speak(d: float) -> void:
	_tail = maxf(0.0, _tail - d); _loud = maxf(0.0, _loud - d * 0.6)
	if out.is_empty(): return
	if _play == null: _player.play(); _play = _player.get_stream_playback()
	_player.volume_db = linear_to_db(maxf(0.0001, 0.0 if quiet else voice.volume)); var n := mini(_play.get_frames_available(), out.size() / 2)
	if n <= 0: return
	var f := PackedVector2Array(); f.resize(n); var sum := 0.0
	for i in n: var v := out.decode_s16(i * 2) / 32768.0; f[i] = Vector2(v, v); sum += v * v
	_play.push_buffer(f); out = out.slice(n * 2); played += n / 24000.0; _tail = 0.45; _loud = maxf(_loud, sqrt(sum / n) * (0.0 if quiet else voice.volume)); front.sim.by_slot[slot].set_meta("talk", Time.get_ticks_msec() + 500)

# --- sound in -------------------------------------------------------------------------------------------------------------------------
func feed(b: PackedVector2Array, rate: float) -> void:
	## Microphone sound at the rate of this PC, turned into 16,000 values a second without losing any between two calls.
	var step := rate / 16000.0; var n := b.size()
	while _pos < n:
		var i := int(_pos); var a := _last if i == 0 else (b[i - 1].x + b[i - 1].y) * 0.5; var c := (b[i].x + b[i].y) * 0.5; _ear.append(lerpf(a, c, _pos - i)); _pos += step
	_pos -= n
	if n > 0: _last = (b[n - 1].x + b[n - 1].y) * 0.5
	while _ear.size() >= 640: _slice(_ear.slice(0, 640)); _ear = _ear.slice(640)

func _slice(s: PackedFloat32Array) -> void:
	## 40 ms. While the agent speaks through loudspeakers, the microphone hears the agent too. Only a voice clearly louder than that echo passes.
	if mute: return
	var sum := 0.0; var pcm := PackedByteArray(); pcm.resize(s.size() * 2)
	for i in s.size(): sum += s[i] * s[i]; pcm.encode_s16(i * 2, int(clampf(s[i], -1.0, 1.0) * 32767.0))
	var rms := sqrt(sum / s.size()); voice.level = lerpf(voice.level, clampf(rms * 9.0, 0.0, 1.0), 0.4)
	if rms > maxf(0.012, _floor * 3.0): _rest = 0.0 if not talking() else _rest
	else: _floor = lerpf(_floor, rms, 0.05)
	if talking() and not _open and voice.cfg.echo == "speakers":
		var echo := _loud * _leak; var over := rms > maxf(maxf(0.02, _floor * 4.0), echo * 2.2); _over = _over + 0.04 if over else maxf(0.0, _over - 0.08); _held.append(pcm)
		if not over and _loud > 0.02: _leak = clampf(lerpf(_leak, rms / _loud, 0.03), 0.02, 1.5)
		if _held.size() > 12: _held.pop_front()
		if _over < 0.16: link.hear(_blank); return
		_open = true; _hush(); _cut = true                    # stop at once here, without waiting for the service to notice
		for h in _held: link.hear(h)
		_held.clear(); return
	if not talking(): _open = false; _held.clear(); _over = 0.0
	link.hear(pcm)
var _blank := _zero()
static func _zero() -> PackedByteArray: var z := PackedByteArray(); z.resize(1280); return z

func set_mute(m: bool) -> void:
	mute = m; _ear = PackedFloat32Array(); voice.level = 0.0
	if m and link: link.pause()
	voice.changed.emit()

func _process(d: float) -> void:
	if not on: return
	if _wait > 0.0:
		_wait -= d
		if _wait <= 0.0: _wait = -1.0; _keep(); _connect(link.handle if link else "")
		return
	link.poll()
	if not on: return
	_speak(d); _rest += d
	if _halt > 0.0:
		_halt -= d
		if _halt <= 0.0: _stop_now()
	if not link.ready: if _rest > 20.0: _fail("The live voice service did not answer.", 60.0)
	if not on or not link.ready: return
	voice._set_mode("speaking" if talking() else ("working" if not jobs.is_empty() else "listening"))
	if not jobs.is_empty() or talking(): _rest = 0.0
	if _rest > REST: stop(); ended.emit("The voice line rests after a long silence. Press the microphone to go on.", false)

# --- trying a voice -------------------------------------------------------------------------------------------------------------------
var _trial: LiveLink
func preview(s: String) -> String:
	## Speaks one sentence with this agent's voice, through the real service. Returns what went wrong, or nothing.
	if on: return "End the conversation first."
	_reset(); var l := LiveLink.Gemini.new(); _trial = l; slot = s; var st := {"end": false, "why": ""}
	l.sound.connect(_sound); l.opened.connect(func(): l.tell("Introduce yourself to me in one short sentence.")); l.turn_over.connect(func(): st.end = true); l.lost.connect(func(_c, w): st.end = true; st.why = w if w != "" else "The line was closed")
	if not l.open(_spec(s, "You are %s, %s. %s %s" % [brain.name_of(s), brain.people[s].title, cat.manner.get(s, ""), "Speak Hindi." if _lang(s) == "hi-IN" else ""], [])): return "The service cannot be reached"
	var t := 0.0
	while (not st.end or talking()) and t < 25.0 and _trial == l and not on:
		l.poll(); _speak(get_process_delta_time()); t += get_process_delta_time(); await get_tree().process_frame
	brain.router._use(service().id, 1, l.used_in, l.used_out); l.close()
	if _trial == l and not on: _hush()
	return st.why if t < 25.0 else "The service did not answer"
