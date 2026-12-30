class_name Front
extends Node
## The front desk: takes a typed or spoken sentence, finds out who it is for and what it is, and starts the real work.
## Simple computer orders run at once without any AI. Orders to build something become a team mission. Everything else goes to the agent.
signal focus(slot: String)
signal toast(text: String, bad: bool)
signal started(mission: String)
const CLOUDY := "(?i)\\b(in|on|to|into) (the |my )?cloud\\b|\\bcloud (mein|me|main|par|pe|ko)\\b"
var brain: Brain
var voice: Voice
var cloud: Cloud
var sim: Simulation
var called := {}

func setup(b: Brain, v: Voice, s: Simulation, extra: Dictionary) -> void:
	brain = b; voice = v; sim = s; called = Orders.names(b.people, extra); voice.heard.connect(func(t, who): take(t, who, true));
	brain.flows.due.connect(func(f): toast.emit("Running workflow: %s" % f.name, false); brain.talk(f.agent, f.order))

func take(text: String, who := "", spoken := false, extra := []) -> void:
	text = text.strip_edges(); voice.chatty = spoken
	if text == "" and extra.is_empty(): return
	voice.hush(); var o := Orders.split(text, called); var to: String = o.slot if o.slot != "" and not (o.get("about", false) and who != "") else who; var rest: String = o.rest; var full: String = o.get("full", text)               # full keeps the owner's own punctuation
	var h := Orders.halt(rest); if h != "": stop("" if h == "all" else to); return
	if rest == "" and extra.is_empty(): focus.emit(to); if spoken: voice.listen(to)
	if rest == "" and extra.is_empty(): return
	var steps := Orders.quick(rest) if extra.is_empty() else []
	if not steps.is_empty(): if await _quick(steps, rest, spoken): return
	if not steps.is_empty(): to = "desktop"
	if steps.is_empty() and Orders.is_mission(rest):
		if cloud and cloud.connected() and Brain.rx(CLOUDY, rest):
			var id := await cloud.submit(full, {}, extra); var line := "The cloud has it. It goes on when this PC is off, and I report when it is done." if id != "" else cloud.trouble
			focus.emit("command"); brain.said.emit("command", brain.memory.said("command", "you", full)); brain.said.emit("command", brain.memory.said("command", "agent" if id != "" else "note", line, {"mission": id} if id != "" else {})); _answer("command", line, spoken); return
		var lead := to if to != "" else "command"; focus.emit(lead); brain.said.emit(lead, brain.memory.said(lead, "you", full)); brain.missions.attach = extra.filter(func(a): return a.has("text") or a.has("image")); var id := brain.missions.start(full, lead)
		if id == "": _need(lead)
		else: var line := "On it. I'm planning this with the team. You can follow it in Missions, and I'll ask before anything is saved."; brain.said.emit(lead, brain.memory.said(lead, "agent", line, {"mission": id})); _answer(lead, line, spoken); started.emit(id)
		return
	if to == "": to = "command"
	if spoken and to == "desktop" and brain.router.online() and voice.cfg.replies != "never": voice.say(brain.people[to], "Theek hai, karta hoon." if Voice.hinglish(full) else "On it.", false)
	focus.emit(to); var r := await brain.talk(to, full, spoken or voice.cfg.replies == "always", extra)
	if r.ok: _answer(to, r.text, spoken)
	elif not r.get("stopped", false): voice.chatty = false

func _need(slot: String) -> void: brain.said.emit(slot, brain.memory.said(slot, "note", "I need a connected AI service for this. A free one connects in one click.", {"connect": true}))

func _answer(slot: String, text: String, spoken: bool) -> void:
	sim.by_slot[slot].set_meta("talk", Time.get_ticks_msec() + 1200 + mini(text.length(), 300) * 55)
	if voice.cfg.replies == "always" or (spoken and voice.cfg.replies == "voice"): voice.say(brain.people[slot], text)

func _quick(steps: Array, text: String, spoken: bool) -> bool:
	## The owner's own words are the permission for these exact steps. A kind switched off in Settings stays off.
	var who := "desktop"; focus.emit(who); var t := Time.get_ticks_msec(); var said_ := false
	for s in steps:
		if brain.may[s.may] == "off":
			brain.said.emit(who, brain.memory.said(who, "you", text)); brain.said.emit(who, brain.memory.said(who, "note", "“%s” is switched off in Settings, Permissions." % Brain.MAY_TEXT[s.may][0])); return true
		brain.state.emit(who, s.say if s.say != "" else "Working on your computer"); brain.busy[who] = -t; var on := func() -> bool: return brain.busy.get(who, 0) == -t
		var r: Dictionary = await brain.step(s, on)
		if not on.call(): return true                                   # stopped meanwhile
		brain.busy.erase(who); brain.went[who] = r.ok; brain.state.emit(who, "")
		if not r.ok and s.get("guess", false): return false             # not an app on this PC: let the agent think about it
		if not said_: said_ = true; brain.said.emit(who, brain.memory.said(who, "you", text))
		var line: String = (s.say if s.say != "" and s.op != "tube" else str(r.get("text", "Done"))) if r.ok else str(r.text)
		brain.missions.bus.send("ToolUsed", "", who, {"task": line, "ok": r.ok, "result": str(r.get("text", ""))})
		if s == steps[-1]: brain.said.emit(who, brain.memory.said(who, "agent" if r.ok else "note", line + ".", {"via": "Done directly in %.1f s" % ((Time.get_ticks_msec() - t) / 1000.0)})); voice.chatty = false; _answer(who, line, spoken)
	return true

func stop(who := "", talk_on := false) -> void:
	## One agent when a name is given and that agent has something to do: thinking, tools, mouse, keyboard and their part of a mission. The others go on.
	## Without a name, or said to the leader: everybody. Missions pause, so that nothing finished is lost and the owner can go on with them.
	if who not in ["", "command"]:
		var mine: Array = brain.missions.missions.values().filter(func(m): return m.phase == "running" and m.tasks.any(func(t): return t.agent == who and t.state in ["active", "recovering"])); var had: bool = brain.busy.has(who) or not mine.is_empty() or brain.now.has(who)
		voice.hush(); brain.stop(who)
		for m in mine: brain.missions.pause(m.id)
		if had: toast.emit("%s has stopped." % brain.name_of(who), false); return
	var any := not brain.busy.is_empty() or (voice.mode != "off" and not talk_on)
	if talk_on: voice.hush()
	else: voice.cancel()
	brain.stop()
	for m in brain.missions.missions.values(): if m.phase in ["planning", "briefing", "running"]: brain.missions.pause(m.id); any = true
	if cloud and cloud.connected(): for m in cloud.live(): cloud.stop(m.id); any = true
	toast.emit("Everything is stopped. A paused mission can be continued." if any else "Nothing is running.", false)
