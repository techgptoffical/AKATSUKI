extends Node
## Drives the real app through its interface, checks what happens and saves screenshots.
## -- --tour <out_dir> [quiet] [house] [ui] [ai <port>] [live] [voice] [order] [team] [figure [card]] [pause] [note] [hands]
## quiet = never takes the focus. live = the free keyless service, over the internet. voice = spoken orders from .tmp/say*.wav. hands = real mouse and keyboard in Notepad; run it only with the owner present, who must press Allow.
var main: Node
var sh: Shell
var sim: Simulation
var out := ""
var fails := []
var whole := true                 # false while a part runs: a part that breaks off is a failure

func ok(c: bool, what: String) -> void: if not c: fails.append(what); print("FAIL ", what)
func secs(s: float) -> void: await get_tree().create_timer(s).timeout
func wait(f: Callable, s: float) -> bool:
	var end := Time.get_ticks_msec() + int(s * 1000)
	while Time.get_ticks_msec() < end:
		if f.call(): return true
		await get_tree().process_frame
	return false
func snap(n: String) -> void:
	sh._sw = sh._side_goal(); sh._pw = sh.panel.bar_width() + Shell.M if sh.panel.bar_width() > 0.0 and sh.page == "home" else 0.0; sh.layout(); sh._tick = 0.0; sh._haze = 0.0 if sh.page == "home" else 1.0; sh._veil.visible = sh.page != "home"; sh._veil.material.set_shader_parameter("on", sh._haze); for p in [sh.pages, sh.settings, sh.clouds, sh.lives, sh._sheet, sh._dim]: p.create_tween().tween_property(p, "modulate:a", 1.0, 0.0)
	for i in 4: await get_tree().process_frame
	main.world.rig.snap()
	for i in 6: await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg("%s/%s.jpg" % [out, n], 0.93)
func skip(s: float) -> void: for i in int(s / 0.1): sim.step(0.1)
func key(k: Key, ctrl := false) -> void: var e := InputEventKey.new(); e.keycode = k; e.pressed = true; e.ctrl_pressed = ctrl; Input.parse_input_event(e); await get_tree().process_frame; await get_tree().process_frame

func _ready() -> void:
	main = get_parent(); sh = main.shell; sim = main.sim; var a := OS.get_cmdline_user_args(); out = a[a.find("--tour") + 1]; if "quiet" in a: get_window().unfocusable = true
	sh.world.sky.mode = "fixed"; sh.prefs.time = 13.0; sh.apply(); skip(70.0); await secs(0.3)
	var say := a.find("lang"); Lang.use(a[say + 1] if say >= 0 else "en"); sh.prefs.language = Lang.code; Lang.collect = say >= 0
	if "house" in a: await _house()
	if "duty" in a: await _at_work()
	if "make" in a: await _make_language(a[a.find("make") + 1])
	if "ui" in a: await _ui()
	if "talk" in a: whole = false; await _talk(a[a.find("talk") + 1], a[a.find("talk") + 2]); ok(whole, "the talk part broke off")
	if "ai" in a: await _ai(a[a.find("ai") + 1])
	if "live" in a: await _live()
	if "voice" in a: await _voice()
	if "order" in a: await _spoken_mission()
	if "team" in a: await _team()
	if "borrow" in a: await _borrow()
	if "permit" in a: await _permit_check()
	if "pause" in a: await _pause_check()
	if "cloud" in a: whole = false; await _cloud(a[a.find("cloud") + 1]); ok(whole, "the cloud part broke off")
	if "note" in a: sh.go("missions"); sh.toast("Mission complete."); await secs(0.4); await snap("note_missions"); sh.go("home"); sh.toast("Mission complete."); await secs(0.4); await snap("note_home")
	if "figure" in a: await _figure()
	if "board" in a: await _board()
	if say >= 0: _missing()
	if "hands" in a: await _hands()
	print("TOUR faults=", sim.faults, " fails=", fails, " result=", "PASS" if fails.is_empty() and sim.faults.is_empty() else "FAIL"); get_tree().quit()

func _voice_in(l: LiveTalk, s: float, loud: float) -> void:
	## A made-up voice at the usual rate of a microphone, in real time.
	var t := 0.0; var k := 0
	while t < s and l.on:
		var d := get_process_delta_time(); t += d; var n := int(48000 * d); var b := PackedVector2Array(); b.resize(n)
		for i in n: k += 1; var x := loud * sin(k * 0.031) * (0.6 + 0.4 * sin(k * 0.0004)); b[i] = Vector2(x, x)
		l.feed(b, 48000.0); await get_tree().process_frame
func _talk(ai_port: String, port: String) -> void:
	## A live conversation against tools/fake_live.py: talk, real tool work, speaking over the answer, a renewed line, another agent, no allowance left.
	var l: LiveTalk = main.live; var v: Voice = main.voice; var ai: AiRouter = main.ai; ai.info.gemini.url = "http://127.0.0.1:%s/good" % ai_port; ai.keys["gemini"] = "test-key"; await ai.connect_provider("gemini"); ok(ai.online(), "no AI for the work"); l.url = "ws://127.0.0.1:" + port; ai.keys["gemini"] = "live-key-1234"; v.volume = 0.05
	ok(l.can(), "live voice not offered"); ok(not l._system("knowledge").contains("Hinglish"), "fixed language in the instructions"); ok(l.service().agents.values().size() == 11 and l.service().agents.keys().all(func(k): return l.service().agents.values().count(l.voice_of(k)) == 1), "voices are not eleven different ones"); ok(l.service().voices[l.voice_of("knowledge")][0] == "f", "voice of the knowledge agent")
	sh.go("settings", "voice"); await snap("talk_0_settings"); sh.settings.find_children("*", "ScrollContainer", true, false).filter(func(x): return x.is_visible_in_tree()).map(func(x): x.scroll_vertical = 620); await snap("talk_0_voices"); sh.go("home"); var why := await l.preview("knowledge"); ok(why == "" and l.played > 0.5, "preview: " + why)
	v.cfg.live = "ask"; var asked := []; var say_no := func(q): if not q.has("closed"): asked.append(q.title); sh.brain.answer(q.id, true)
	sh.brain.permit.connect(say_no); ok(await v._agreed("knowledge") and asked.size() == 1 and v.cfg.live == "on" and await v._agreed("knowledge") and asked.size() == 1, "consent is asked exactly once"); sh.brain.permit.disconnect(say_no); ai.keys["gemini"] = "live-key-1234"
	var m := sh.brain.memory; l.start("knowledge"); ok(await wait(func(): return l.link and l.link.ready, 8.0), "no line"); await secs(0.2); ok(v.mode == "listening", "mode " + v.mode); ai.keys["gemini"] = "test-key"; await _voice_in(l, 0.7, 0.35); await snap("talk_1_listening"); await _voice_in(l, 1.0, 0.0)
	ok(await wait(func(): return l.talking(), 5.0), "no answer"); ok(v.mode == "speaking", "mode " + v.mode); await snap("talk_2_speaking"); ok(await wait(func(): return m.of("knowledge").talk.any(func(e): return e.who == "agent" and not e.has("voice")), 20.0), "the real work gave no result"); ok(await wait(func(): return m.of("knowledge").talk.any(func(e): return "dikkat mili" in e.text), 12.0), "the result was not spoken"); ok(m.of("knowledge").talk.any(func(e): return e.who == "you" and e.text == "mera sponsorship contract dekho aur batao koi dikkat hai kya"), "transcript %s" % [m.of("knowledge").talk.map(func(e): return e.text)]); await wait(func(): return not l.talking(), 5.0); await snap("talk_3_chat")
	var k: Array = m.of("knowledge").talk; ok(k.size() > 1 and k[0].who == "you" and not k[1].has("voice"), "order of the conversation")
	await _voice_in(l, 0.6, 0.35); await _voice_in(l, 1.0, 0.0); ok(await wait(func(): return l.talking() and l.played > 1.0, 5.0), "no second answer"); await _voice_in(l, 0.7, 0.012); ok(l.talking(), "a faint echo stopped the answer"); var t := Time.get_ticks_msec(); _voice_in(l, 0.6, 0.45); ok(await wait(func(): return not l.talking(), 2.0), "speaking over the answer did not stop it"); print("TALK stopped %d ms after the owner began" % (Time.get_ticks_msec() - t)); await secs(0.8); ok(not l.talking(), "the old answer came back")
	var bz := sh.brain.busy; bz["knowledge"] = 77; bz["research"] = 78; await _voice_in(l, 1.0, 0.0); ok(await wait(func(): return not bz.has("knowledge"), 5.0), "the word stop did not stop the work"); ok(bz.has("research"), "it stopped another agent too"); ok(l.on, "the talk ended with the work")
	l._heard("sab band karo"); ok(await wait(func(): return bz.is_empty(), 3.0), "stop everybody"); l._heard("stop"); l._heard(" the music please"); bz["knowledge"] = 79; await secs(0.8); ok(bz.has("knowledge"), "a sentence that only begins with stop"); bz.clear(); l.words = ""
	l.stop(); l.ended.emit("", false); await secs(0.2); ok(v.mode == "off", "mode after stop " + v.mode)
	ai.keys["gemini"] = "live-key-1234"; l.start("knowledge"); await wait(func(): return l.link and l.link.ready, 8.0); await secs(0.3); var first := l.link; l.link.tell("go away"); ok(await wait(func(): return l.link != first and l.link.ready, 8.0), "the line was not renewed"); l.set_mute(true); await _voice_in(l, 0.5, 0.5); ok(v.level == 0.0 or v.level < 0.5, "level"); await snap("talk_4_muted"); l.set_mute(false)
	l.link.tell("hand over"); ok(await wait(func(): return l.on and l.slot == "research" and l.link and l.link.ready, 8.0), "no hand over"); await secs(0.3); l.link.tell("drop"); ok(await wait(func(): return not l.on, 12.0), "quota did not end the talk"); ok(not l.can(), "it would try again at once"); await secs(0.3); await snap("talk_5_no_allowance"); ok(ai.used("gemini").calls > 0, "use was not counted"); ai.cool.erase("live"); whole = true

func _at_work() -> void:
	## How everybody looks at the own workstation. The steps are set by hand and marked active, so no AI runs.
	var t := func(who: String, st: String, needs := [], note := "") -> Dictionary: var x := LiveProvider._task(who, "Step of this check", "", needs); x.state = st; x.note = note; return x
	var all := ["engineering", "knowledge", "research", "automation", "creative", "resources", "evolution", "oversight", "desktop"]; var m := {"id": "T1", "goal": "Look at the workstations", "phase": "running", "team": ["command"] + all, "tasks": all.map(func(k): return t.call(k, "active")), "timer": 0.0, "progress": 0.0, "started": 0.0, "files": {}, "attach": [], "exported": ""}
	sim.provider.missions["T1"] = m; sim.step(0.1); skip(0.6); sh.world.rig.shot("house"); await snap("duty_0_called"); skip(75.0); await snap("duty_1_house")
	for p in [["engineering", "engineering"], ["archive", "knowledge"], ["research", "research"], ["automation", "automation"], ["creative", "creative"], ["resources", "resources"], ["lab", "evolution"], ["oversight", "oversight"], ["desktop", "desktop"]]: ok(sim.by_slot[p[1]].at_work(), p[1] + " is not at work"); sh.world.rig.shot(p[0]); await snap("duty_" + p[0])
	m.tasks[2].note = "queued, free again in 40 s"; m.tasks[7] = t.call("oversight", "waiting", [0]); m.tasks[0].state = "recovering"; skip(60.0); for p in ["research", "oversight", "recovery"]: sh.world.rig.shot(p); await snap("duty_wait_" + p)
	sim.provider.missions.erase("T1"); skip(1.0); sh.world.rig.shot("house")
func _make_language(c: String) -> void:
	## A real run over the internet with the keyless free service, as the button in the settings does it. Kept in out/<code>.json.
	var from := out.path_join("../%s.json" % c)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(Lang.dir)); if FileAccess.file_exists(from): Lang._put(Lang.path(c), JSON.parse_string(FileAccess.get_file_as_string(from)))
	else:
		sh.ai.set_on("kilo", true); await wait(func(): return sh.ai.online(), 30.0); var t0 := Time.get_ticks_msec(); var why: String = await Lang.make(c, sh.ai, func(x: int, y: int): print("LANG %d of %d after %d s" % [x, y, (Time.get_ticks_msec() - t0) / 1000])); ok(why == "", "language: " + why); print("LANG made ", Lang.texts(c).size())
		if why == "": Lang._put(from, Lang.texts(c))
	Lang.use(c); sh.prefs.language = c; sh.apply()
func _missing() -> void:
	## Texts that reached the screen without a translation.
	Lang.collect = false; var f := FileAccess.open(out + "/missing.json", FileAccess.WRITE); f.store_string(JSON.stringify(Lang.missing.keys(), "\n"))
func _press(where: Node, words: String) -> bool:
	for b in where.find_children("*", "Button", true, false): if b.text == words and b.is_visible_in_tree() and not b.disabled: b.pressed.emit(); return true
	ok(false, "no button " + words); return false
func _cloud(port: String) -> void:
	## The Cloud page from nothing to the report, pressed like the owner would, against cloud/test/cf.mjs on this PC.
	var c: Cloud = sh.cloud; var p := sh.clouds; c.testing = true; c.cf_api = "http://127.0.0.1:%s/client/v4" % port; c.gh_api = "http://127.0.0.1:%s" % port; c.at_url = "http://127.0.0.1:%d" % (int(port) + 1); var url: String = sh.ai.info.groq.url; sh.ai.info.groq.url = "http://127.0.0.1:%s/ai" % port; sh.ai.keys["groq"] = "ai-key-1234"; await sh.ai.connect_provider("groq")
	sh.go("cloud"); await snap("cloud_1"); p._fields.cf.text = "cf-wrong"; _press(p, "Connect"); await wait(func(): return c.checks.cf.get("state", "") == "bad", 8.0); await snap("cloud_1_wrong"); p._fields.cf.text = "cf-good"; _press(p, "Connect"); ok(await wait(func(): return p._at == 2, 8.0), "step 2"); await snap("cloud_2")
	p._fields.gh.text = "gh-good"; _press(p, "Connect"); ok(await wait(func(): return p._at == 3, 8.0), "step 3"); await snap("cloud_3"); var sw := p.find_children("*", "CheckButton", true, false).filter(func(x): return x.is_visible_in_tree()); ok(sw.size() == 2 and not sw[0].button_pressed and not sw[1].button_pressed, "nothing may be shared before a tick"); sw[0].button_pressed = true; _press(p, "Continue"); await snap("cloud_4")
	_press(p, "Activate Cloud"); await secs(1.2); await snap("cloud_5_working"); ok(await wait(func(): return c.connected() and c.busy == "", 40.0), "activate %s" % [c.steps]); await snap("cloud_6_empty"); p._box.input.text = "Make a page that adds two numbers"; p._box._send(); ok(await wait(func(): return not c.live().is_empty(), 15.0), "mission sent"); await snap("cloud_7_mission"); sh.watch(c.live()[0].id if not c.live().is_empty() else ""); for t in LivePage.TABS: sh.lives.tab = t[0]; sh.lives.refresh(); await snap("cloud_7_live_" + t[0])
	sh.go("cloud")
	sh.close_sheet(); p.hand_over(); await snap("cloud_8_handover"); _press(sh._sheet, "Hand over and shut down"); ok(await wait(func(): return sh._off > 0.0, 15.0), "countdown"); await secs(0.3); await snap("cloud_9_countdown"); _press(sh._sheet, "Keep this PC on"); await secs(0.3); ok(sh._off == 0.0, "the countdown goes on"); var d := ProjectSettings.globalize_path("user://test/My Shop"); DirAccess.make_dir_recursive_absolute(d); for f in ["index.html", ".env", "app.js"]: FileAccess.open(d + "/" + f, FileAccess.WRITE).store_string("x")
	p.show_folder(d); await snap("cloud_10_folder"); sh.close_sheet(); ok(await wait(func(): c.sync(); return not c.cfg.last.is_empty(), 75.0), "report"); await secs(0.5); await snap("cloud_11_report"); sh.close_sheet(); sh.go("cloud"); await snap("cloud_12_done"); sh.open_mission(c.cfg.last.items[0].id); await snap("cloud_13_mission_page"); sh.lives.tab = "shots"; sh.lives._deep = true; sh.watch(c.cfg.last.items[0].id); await snap("cloud_14_live_shots"); sh.lives.tab = "tests"; sh.lives.refresh(); await snap("cloud_14_live_tests")
	await _watch_browser(c); whole = true; sh.ai.info.groq.url = url

func _watch_browser(c: Cloud) -> void:
	## An agent of the cloud uses a real Chrome. The picture in the app comes from that Chrome, and so does what the owner does in it.
	var id: String = await c.submit("Look at https://www.iana.org/help/example-domains and explain it"); ok(id != "", "browser mission: " + c.trouble); sh.watch(id); var l := sh.lives; var e := l._eye
	ok(await wait(func(): c.watched = id; return e.state == "live" and e.frames > 0, 40.0), "no live picture: %s %s" % [e.state, c.state.missions[0].get("browser")]); await secs(0.6); ok(l.tab == "screen" and l._screen.visible and e.url.contains("iana.org"), "live view " + e.url); await snap("browser_1_live"); print("BROWSER live, picture ", e._tex.get_size(), " page ", e.page)
	_press(l, "Take over"); ok(await wait(func(): return e.steer, 6.0), "take over"); await secs(0.3); var spot := e.area().position + e.area().size * Vector2(0.906, 0.065)          # the word About in the page's own menu
	for down in [true, false]: var w := InputEventMouseButton.new(); w.button_index = MOUSE_BUTTON_LEFT; w.pressed = down; w.position = spot; e._gui_input(w); await secs(0.08)
	ok(await wait(func(): return e.url.ends_with("/about"), 8.0), "the owner's click did not arrive: " + e.url); await secs(1.0); await snap("browser_2_hands"); l._wide = true; l._room(); l._eye_says(); await snap("browser_2_wide"); l._wide = false; l._room(); l._eye_says()
	var shots: int = int(c.live()[0].pics); await secs(9.0); await c.sync(); ok(int(c.live()[0].pics) <= shots + 1, "the agent goes on while the owner has the browser"); _press(l, "Give it back"); ok(await wait(func(): return not e.steer, 6.0), "give back")
	ok(await wait(func(): return c.live().is_empty(), 60.0), "browser mission did not end"); await wait(func(): return not l._screen.visible, 10.0); ok(not l._screen.visible and e.link == null, "the live view stays open"); l.refresh(); await secs(2.5); ok(l._view.find_children("*", "TextureButton", true, false).size() >= 3, "recorded pictures"); await snap("browser_3_recorded"); print("BROWSER ", c.state.used.get("browser"), " s used, ", c.log.filter(func(x): return x.mission == id).map(func(x): return x.type))

func _house() -> void:
	var rig: PixelRig = main.world.rig
	for id in main.world.house.rooms:                          # click every room in the overview: it must open and be fitted into the free area
		rig.shot("house"); rig.snap(); await get_tree().process_frame; var q: Rect2 = main.world.house.rooms[id].rect
		main.click(rig.to_ui(q.position + Vector2(q.size.x * 0.5, 16))); rig.snap(); var fit := Rect2(rig.to_ui(q.position), Vector2.ZERO).expand(rig.to_ui(q.end)); var free := sh.free_area(); free.size.y -= sh.bottom()
		ok(rig.room_id == id, "clicking %s opened %s" % [id, rig.room_id]); ok(free.grow(2).encloses(fit) and maxf(fit.size.x / free.size.x, fit.size.y / free.size.y) > 0.93, "%s not fitted: %s in %s" % [id, fit, free])
		await snap("room_" + id)
	rig.shot("desktop"); rig.snap(); main.click(rig.to_ui(Vector2(520, 1000))); ok(rig.room_id == "research", "a neighbouring room did not open")
	main.click(rig.to_ui(Vector2(2800, 200))); ok(rig.overview(), "clicking the sky did not return to the house")
	var g: Agent = sim.by_slot.creative; main.pick("creative"); var goal: Dictionary = main.world.house.slots.filter(func(s): return s.room == "kitchen" and s.taken == "" and Agent.LEISURE.has(s.kind))[0]; main.send(goal); ok(g.place == goal, "the agent did not accept the click")
	for i in 90: if not g.seated: skip(1.0)
	ok(rig.room_of(g) == "kitchen", "the agent did not reach the kitchen"); main.pick("")

func _ui() -> void:
	sh.view_room.emit("house"); await snap("1_headquarters"); ok(sh.find_children("*", "RichTextLabel", true, false).filter(func(c): return c.is_visible_in_tree()).is_empty(), "permanent text on the headquarters screen")
	sh.peek("desktop", sh.side._rows.desktop[0]); await snap("2_hover"); sh.peek(""); sh.side._rows.desktop[0].pressed.emit(); await secs(0.8); ok(sh.panel.slot == "desktop" and sh.panel.visible and main.world.rig.follow == main.world.rig.residents.desktop, "clicking an agent did not focus them"); await snap("3_agent")
	sh.panel.more = true; sh.panel._show_about(); await snap("4_about"); sh.panel.more = false; sh.panel.wide = true; sh.panel._build(); await snap("5_wide"); sh.panel.wide = false; sh.panel.minimise(); await snap("6_minimised"); ok(sh.box.visible, "no message box while minimised")
	sh.panel.open("desktop"); sh.layout(); await key(KEY_ESCAPE); ok(sh.panel.slot == "", "Esc did not close the conversation"); sh.side.toggle(); await snap("7_folded"); sh.side.toggle(); await secs(0.4)
	sh.send(sh.brain.name_of("research") + " ka matlab batao", "research"); await secs(0.5); ok(sh.brain.memory.of("research").talk[-1].get("connect", false), "no connection-required message without AI"); await snap("8_connect_needed"); main.pick("")
	var v: Voice = main.voice; sh.go("home"); v.set_process(false); v.mode = "listening"; v.slot = "knowledge"; v.caption = "Mera contract dekho aur batao kya dikkat hai"; for i in 60: v.level = 0.5 + 0.45 * sin(i * 0.7); await get_tree().process_frame
	await snap("9_talk"); v.mode = "off"; v.slot = ""; v.caption = ""; v.set_process(true)                    # only the drawing is checked here, no sound is involved
	sh.go("missions"); await snap("9_missions_empty"); sh.go("activity"); await snap("10_activity_empty"); sh.go("live"); await snap("10_live_empty")
	for t in SettingsPage.TABS: sh.go("settings", t[0]); await snap("set_" + t[0])
	sh.settings.tab = "providers"; sh.settings.sel = "groq"; sh.settings._draw_tab(); await snap("set_provider_groq"); sh.settings.start_free(); await snap("set_start_free"); sh.close_sheet(); sh.go("home")
	sh._permit({"id": 900, "slot": "desktop", "title": "Let %s use your mouse and keyboard for this job?" % sh.brain.name_of("desktop"), "detail": "Write a note in Notepad", "danger": false}); await snap("11_permission"); sh._drop(900); ok(not sh._ask.visible, "the question stayed")
	for t in [["morning", 7.2, "clear"], ["evening", 18.5, "clear"], ["night", 23.0, "clear"], ["rain", 15.0, "rain"]]: sh.prefs.time = t[1]; sh.prefs.weather = t[2]; sh.apply(); sh.world.sky.wet = 1.0 if t[2] == "rain" else 0.0; await snap("sky_" + t[0])
	sh.prefs.time = 13.0; sh.prefs.weather = "clear"; sh.world.sky.wet = 0.0; sh.apply(); ok(sh.sound.loops.is_empty(), "a background sound is playing"); if "quiet" in OS.get_cmdline_user_args(): return
	await key(KEY_F11); await secs(0.6); ok(not sh.root.visible, "full screen kept the interface"); await snap("12_full"); await key(KEY_ESCAPE); await secs(0.6); ok(sh.root.visible, "Esc did not bring the interface back")

func _ai(port: String) -> void:
	## Real requests against the stand-in service of tools/fake_ai.py on this computer.
	var ai: AiRouter = main.ai; var p := sh.settings; var live: LiveProvider = sim.provider; sh.go("settings", "providers"); p.sel = "custom"; p._draw_tab(); p._url.text = "http://example.com/v1"; p._key.text = "test-key"; p._save(); ok(not ai.keys.has("custom"), "insecure address accepted")
	p._url.text = "http://127.0.0.1:%s/good" % port; p._key.text = "test-key"; p._save(); ok(await wait(func(): return ai.state.custom.status == "ready", 15.0), "did not connect: " + ai.state.custom.text); ok(not ai.online(), "a paid provider was used before permission")
	p._paid(true); ok(not ai.paid_ok("custom"), "paid use allowed without confirming"); ai.set_paid("custom", true); sh.close_sheet(); await ai.test("custom"); ok(ai.online(), "test failed: " + ai.state.custom.text)
	sh.go("home"); sh.send("hello", "engineering"); ok(await wait(func(): return not sh.brain.busy.has("engineering") and sh.brain.memory.of("engineering").talk.size() >= 2, 15.0) and sh.brain.memory.of("engineering").talk[-1].who == "agent", "no reply")
	main.pick(""); sh.send("Build a landing page for my studio"); await secs(0.3); ok(not live.missions.is_empty(), "the order did not start a mission")
	if live.missions.is_empty(): return
	var m: Dictionary = live.missions.values()[-1]; sim.speed = 8.0; ok(await wait(func(): return m.phase == "running", 30.0), "not running"); sh.watch(m.id); await snap("a0_live"); ok(sh.lives.sessions().any(func(x): return x.id == m.id and x.state == "live"), "a running mission is not marked live"); sh.go("home"); await snap("a0_home"); ok(await wait(func(): return m.phase == "approval", 70.0), "mission stuck in " + m.phase); sim.speed = 1.0; ok(sh._ask.visible, "no approval card"); ok(not DirAccess.dir_exists_absolute(live.out_dir), "files exported before approval"); sh.open_mission(m.id); await snap("a1_approval"); sh.go("activity"); await snap("a1_activity"); for t in LivePage.TABS: sh.lives.tab = t[0]; sh.watch(m.id); await snap("a1_live_" + t[0])
	sh.go("home"); await snap("a1_question"); sh.open_mission(m.id)
	sh.answer(true); ok(m.phase == "done" and FileAccess.file_exists(m.exported.path_join("site/index.html")), "files not exported"); await secs(1.0); ok(FileAccess.file_exists(ai.vault_file) and "test-key" not in FileAccess.get_file_as_string(ai.vault_file) and "test-key" not in FileAccess.get_file_as_string(ai.store), "key not stored encrypted")

func _live() -> void:
	## The real thing: free keyless models, real answers. Used for the demonstration pictures.
	var ai: AiRouter = main.ai; ai.set_on("kilo", true); ok(await wait(func(): return ai.online(), 25.0), "not connected: " + ai.state.kilo.text); sh.go("settings", "providers"); await snap("live_1_connected"); sh.go("home")
	sh.send("In two sentences: when was Godot 4.0 released? Search for it and name your source.", "research"); sh.send("In two sentences, how would you structure a small booking app?", "engineering"); ok(await wait(func(): return sh.brain.busy.is_empty(), 100.0), "answers took too long")
	for s in ["research", "engineering"]: var t: Array = sh.brain.memory.of(s).talk; print(s, ": ", t[-1].who, " | ", str(t[-1].text).left(300), " | steps ", t[-1].get("done", []).map(func(d): return d.what)); ok(t[-1].who == "agent", s + " did not answer"); main.pick(s); await secs(0.5); await snap("live_2_" + s)

func _kilo() -> bool:
	var ai: AiRouter = main.ai
	if not ai.online(): ai.set_on("kilo", true)
	return await wait(func(): return ai.online(), 25.0)

func _speak(n: int, shot := "") -> String:
	## Feeds a recording to the microphone path at its natural speed, then waits for what was understood.
	var v: Voice = main.voice; var b := FileAccess.get_file_as_bytes(out.path_join("../say%d.wav" % n)).slice(46); var s := PackedFloat32Array(); s.resize(b.size() / 2 + 24000); var got := [""]
	for i in b.size() / 2: s[i] = b.decode_s16(i * 2) / 32768.0
	var f := func(t: String, _w: String) -> void: got[0] = t
	v.heard.connect(f); v.listen(); v._mic.stop(); v._mic.queue_free(); v._mic = null; var t0 := Time.get_ticks_msec(); var i := 0                # the real microphone stays closed
	while v.mode == "listening" and i < s.size():
		await get_tree().process_frame; var to := mini(int((Time.get_ticks_msec() - t0) * 16.0), s.size())
		if to - i > 200:
			v._age += (to - i) / 16000.0; v.feed(s.slice(i, to), (to - i) / 16000.0); i = to
			if shot != "" and i > 20000: await snap(shot); shot = ""; t0 = Time.get_ticks_msec() - int(i / 16.0)
	var t1 := Time.get_ticks_msec(); await wait(func(): return v.mode not in ["listening", "thinking"] or got[0] != "", 50.0); print("HEARD %d in %.1f s: %s" % [n, (Time.get_ticks_msec() - t1) / 1000.0, got[0]]); v.heard.disconnect(f); return got[0]

func _voice() -> void:
	ok(await _kilo(), "not connected"); main.voice.volume = 0.05; main.voice.cfg.follow = false; sh.go("home"); var r := sh.brain.memory.of("research")
	var t := await _speak(1, "voice_1_listening"); ok(sh.panel.slot == "research", "the spoken name did not choose the agent: " + t); await secs(0.3); await snap("voice_2_working"); ok(await wait(func(): return sh.brain.busy.is_empty() and not r.talk.is_empty() and r.talk[-1].who == "agent", 90.0), "no answer to a spoken question"); await snap("voice_3_answer")
	if not r.talk.is_empty(): print("research: ", str(r.talk[-1].text).left(300), " | ", r.talk[-1].get("done", []).map(func(d): return d.what))

func _spoken_mission() -> void:
	ok(await _kilo(), "not connected"); main.voice.volume = 0.0
	var t := await _speak(2); var live: LiveProvider = sim.provider; ok(live.missions.size() > 0, "a spoken order did not start a mission: " + t)
	if live.missions.is_empty(): return
	var m: Dictionary = live.missions.values()[-1]; ok(m.lead == "engineering", "led by " + str(m.lead)); ok(await wait(func(): return m.phase in ["briefing", "running"], 60.0), "never planned"); sh.view_room.emit("meeting"); await secs(4.0); await snap("voice_4_mission"); sh.open_mission(m.id); await snap("voice_5_plan"); print("MISSION ", m.goal, " | ", m.tasks.map(func(x): return "%s: %s" % [x.agent, x.name])); live.cancel(m.id); sh.go("home")

func _hands() -> void:
	## A spoken order that opens Calculator, then a job with the real mouse and keyboard. Only the owner can answer the questions; this test never does. The helper is limited to Calculator.
	if not FileAccess.file_exists(out.path_join("../say3.wav")): ok(false, "the spoken order is missing"); return
	sh.brain.desk.only = "Calculator"; sh.brain.desk.heard.connect(func(ev): if ev.event != "partial": print("EVENT ", ev)); ok(await _kilo(), "not connected"); var d := sh.brain.memory.of("desktop"); var t0 := Time.get_ticks_msec(); await _speak(3); ok(await wait(func(): return d.talk.size() > 1, 60.0), "nothing was opened"); if not fails.is_empty(): return
	print("OPEN total %.1f s: %s" % [(Time.get_ticks_msec() - t0) / 1000.0, d.talk.map(func(e): return e.text)])
	await secs(2.0); t0 = Time.get_ticks_msec(); sh.send("Calculator is open. Work out 12 times 34 in it by pressing its buttons, then look at it again and tell me the result it shows.", "desktop"); var n := 0; await secs(0.5)
	while sh.brain.busy.has("desktop") and Time.get_ticks_msec() - t0 < 300000:
		await get_tree().process_frame
		if not sh._asks.is_empty():
			if main.companion and not main.companion.has_meta("log"): main.companion.set_meta("log", true); main.companion.window_input.connect(func(ev): if ev is InputEventMouseButton: print("CARD PRESS " if ev.pressed else "CARD RELEASE ", ev.position))
			print("ASKED ", sh._asks[0].title, " | ", sh._asks[0].detail); await secs(0.6); if main.companion: main.companion.get_texture().get_image().save_png("%s/hands_ask_%d.png" % [out, n])
			n += 1; var t1 := Time.get_ticks_msec(); await wait(func(): return sh._asks.is_empty(), 120.0); print("ANSWERED after %.1f s, still open: %s" % [(Time.get_ticks_msec() - t1) / 1000.0, not sh._asks.is_empty()])
		if main.companion and not FileAccess.file_exists(out + "/hands_companion.png"): await secs(0.5); if main.companion: main.companion.get_texture().get_image().save_png(out + "/hands_companion.png")
	var e: Dictionary = d.talk[-1]; print("HANDS %.1f s %s | %s | %s" % [(Time.get_ticks_msec() - t0) / 1000.0, e.who, e.text, e.get("done", []).map(func(x): return [x.what, x.ok])])
	var r := await sh.brain.desk.ask("look", {"title": "Calculator", "ocr": true, "image": true}); var shown: Array = r.get("text", []) if r.ok else []; shown = shown.map(func(x): return str(x.t)).filter(func(x): return x.begins_with("Display is")); print("CALCULATOR SHOWS ", shown)                # read on this PC only, not by the AI
	if r.has("image"): var f := FileAccess.open(out + "/hands_calculator.jpg", FileAccess.WRITE); f.store_buffer(Marshalls.base64_to_raw(r.image)); f.close()
	ok(e.who == "agent" and shown.any(func(x): return "408" in x), "the desktop job failed"); await snap("hands_done")

func _team() -> void:
	## A complete real mission by several agents, up to the owner's approval and the saved files (in the test folder).
	ok(await _kilo(), "not connected"); var t0 := Time.get_ticks_msec(); sh.go("missions"); sh.mission("Make a one-page website for a small book shop called Paper Lantern: a hero, six books with prices, opening hours and a contact section. Plain HTML and CSS, with one SVG logo drawn by the creative agent."); var live: LiveProvider = sim.provider; var m: Dictionary = live.missions.values()[-1]; sh.pages.sel = m.id
	ok(await wait(func(): return m.phase == "running", 60.0), "never started"); await secs(3.0); await snap("team_1_page"); sh.go("home"); var who: Array = m.team.filter(func(x): return x != "command"); main.pick(who[0]); await secs(9.0); await snap("team_2_agent"); main.pick(""); await snap("team_3_house")
	ok(await wait(func(): return m.phase in ["approval", "paused"], 260.0) and m.phase == "approval", "stuck in " + m.phase); print("TEAM %.0f s, %s, files %s" % [(Time.get_ticks_msec() - t0) / 1000.0, m.tasks.map(func(x): return "%s: %s (%s)" % [x.agent, x.name, x.get("via", "")]), m.files.keys().map(func(f): return "%s %d" % [f, str(m.files[f]).length()])]); await snap("team_4_approval"); sh.open_mission(m.id)
	if m.phase == "approval": sh.answer(true)
	ok(m.files.keys().any(func(f): return f.get_file() == "index.html") and m.files.keys().all(func(f): return f.length() < 60), "no proper page among the files: %s" % [m.files.keys()]); ok(FileAccess.file_exists(str(m.exported).path_join(m.files.keys()[0])), "files not saved")
	await secs(0.5); await snap("team_5_done"); sh.go("activity"); await snap("team_6_activity"); print("SAVED ", m.exported, " faults ", Checks.files(m.files), " used ", main.ai.used("kilo"))

func _board() -> void:
	## The Live workspace with work in every state. The mission stands only in this test's own folder and no AI is asked.
	var p: LiveProvider = sim.provider; var mk := func(id: String, goal: String, phase: String, l: Array) -> Dictionary: var m := {"id": id, "goal": goal, "lead": "command", "tasks": l.map(func(t): var d := LiveProvider._task(t[0], t[1], "", []); d.state = t[2]; d.since = p.bus.clock - 200.0; return d), "team": ["command"] + l.map(func(t): return t[0]), "phase": phase, "timer": 0.0, "progress": 0.0, "started": 0.0, "attach": [], "files": {}, "exported": ""}; p.missions[id] = m; return m
	mk.call("M20260101-01", "Write a report about solar power", "done", [["research", "Find sources", "done"], ["knowledge", "Write the report", "done"]]); var m: Dictionary = mk.call("M20260101-02", "Build a booking page for a small café", "running", [["creative", "Colours, layout and pictures", "done"], ["engineering", "Build the booking page", "active"], ["automation", "Write the form checks", "recovering"], ["oversight", "Review the result", "waiting"]]); m.tasks[3].needs = [1]
	mk.call("M20260101-03", "Make a poster", "paused", [["creative", "Draw", "waiting"]]); m.tasks[2]["run"] = 1; sh.lives.sel = m.id; sh.go("live"); await secs(0.6); await snap("board_1_mission"); var l := sh.lives; var row: Dictionary = l.sessions().filter(func(x): return x.id == m.id)[0]
	ok(LivePage.percent(l._far_along(row)) == 40 and l._brief(row) == "40% done", "percent %s %s" % [l._far_along(row), l._brief(row)]); ok(l._jobs(row).map(func(j): return j[2]) == ["done", "done", "work", "fix", "wait"], "states %s" % [l._jobs(row)]); ok(l._team.get_child_count() == 5 and not l._deep, "one line for each agent")
	_press(l, "Details"); await secs(0.4); await snap("board_2_details"); ok(l._split.visible and not l._over.visible, "details"); _press(l, "Overview"); await secs(0.3); ok(l._over.visible, "overview")
	for s in [["desktop", "Open the news channel on YouTube", "Opening the channel on YouTube"], ["research", "Find three good microphones under 5000 rupees", "Reading rtings.com"]]: sh.brain.memory.said(s[0], "you", s[1]); sh.brain.busy[s[0]] = 1; sh.brain.state.emit(s[0], s[2])
	p.bus.send("ToolUsed", "", "desktop", {"task": "Opening Notepad", "ok": true, "result": ""}); l.sel = LivePage.DIRECT; l.refresh(); await secs(0.6); await snap("board_3_orders"); ok(l._alone().size() == 2, "busy agents %s" % [l._alone()])
	sh.front.take("%s, ruk ja" % sh.brain.name_of("desktop"), "", true); await secs(0.4); ok(not sh.brain.busy.has("desktop") and sh.brain.busy.has("research") and m.phase == "running", "stopping one agent touches the others"); sh.brain.busy.clear(); sh.brain.now.clear(); m.phase = "cancelled"

func _figure() -> void:
	## Only the look of the desktop companion. Nothing on the PC is touched.
	sh._state("desktop", "Opening Notepad"); main._acting("desktop", true); await secs(0.8); ok(main.companion != null, "the companion did not appear"); sh.brain._heard({"event": "want", "on": true}); await secs(0.4); main.companion.get_texture().get_image().save_png(out + "/figure_1.png"); sh.brain._heard({"event": "want", "on": false})
	sh._permit({"id": 901, "slot": "desktop", "title": "Use your mouse and keyboard for this job?", "detail": "Write a note in Notepad", "danger": false}); await secs(0.5); main.companion.get_texture().get_image().save_png(out + "/figure_2.png"); ok(main.companion.unfocusable, "the companion takes the focus"); if "card" in OS.get_cmdline_user_args(): await secs(1.5); await _press_allow()
	sh._drop(901); sh._permit({"id": 902, "slot": "desktop", "title": "Let %s use your computer for this job?" % sh.brain.name_of("desktop"), "detail": "Write a note in Notepad\nSees windows, clicks and types. Window text goes to your AI service.", "danger": false, "words": ["No", "Allow"], "all": true}); await secs(0.5); main.companion.get_texture().get_image().save_png(out + "/figure_3.png"); await snap("ask_all"); sh._drop(902)
	sh.brain.memory.said("desktop", "agent", "I opened Notepad and wrote the note."); sh._state("desktop", ""); main._acting("desktop", false); await secs(1.2); ok(main.companion != null and main.companion.resting, "nobody to talk to after the job"); main.companion.get_texture().get_image().save_png(out + "/figure_4.png")
	main.companion._end(); await secs(0.2); ok(main.companion == null, "the companion stayed")

func _press_allow() -> void:
	## tools/card_test.py sends genuine Windows click messages to the card's own window, for these made-up questions only.
	sh._asks.clear(); var got := []; var c: Window = main.companion
	for i in 3:
		sh._permit({"id": 910 + i, "slot": "desktop", "title": "Made-up question %d" % i, "detail": "Only for a test of this card, with enough words to need a second line", "danger": false}); await secs(0.4)
		var b: Array = c.bar.find_children("*", "Button", true, false).filter(func(x): return x.text == "Allow"); var p: Vector2 = b[0].get_global_rect().get_center(); print("CARDAT %d %d %d" % [i, p.x, p.y]); got.append(await wait(func(): return sh._asks.is_empty(), 2.5)); sh._asks.clear()
	ok(got == [true, true, true], "clicks on Allow: %s" % [got]); print("CARD answered ", got)

func _borrow() -> void:
	## A job led by the AI in a window that only a real mouse and keyboard can work. Only the owner answers the question. The helper is limited to that window.
	var seen := [0]; var note := ProjectSettings.globalize_path(out.path_join("plain.txt")); sh.brain.desk.only = "AK test window"; sh.brain.desk.heard.connect(func(ev): if ev.event == "real": seen[0] += int(ev.on) else: print("EVENT ", ev)); ok(await _kilo(), "not connected"); if not fails.is_empty(): return
	var pid := OS.create_process("powershell", ["-NoProfile", "-WindowStyle", "Hidden", "-ExecutionPolicy", "Bypass", "-File", ProjectSettings.globalize_path("res://tools/plain_window.ps1"), "-Out", note]); ok(await wait(func(): return FileAccess.file_exists(note), 20.0), "no test window"); await secs(1.5)
	var d := sh.brain.memory.of("desktop"); var t0 := Time.get_ticks_msec(); sh.send("A window called AK test window is open. Press its Start button, then write hello from your agent in its Message field. Check that both worked and tell me what the window says.", "desktop"); await secs(0.5); var held := ""
	while sh.brain.busy.has("desktop") and Time.get_ticks_msec() - t0 < 300000:
		await get_tree().process_frame; var now_ := FileAccess.get_file_as_string(note)
		if now_ != held: held = now_; print("WINDOW %.1f s %s" % [(Time.get_ticks_msec() - t0) / 1000.0, held])
		if not sh._asks.is_empty(): print("ASKED ", sh._asks[0].title); var t1 := Time.get_ticks_msec(); await wait(func(): return sh._asks.is_empty(), 90.0); print("ANSWERED after %.1f s, still open: %s" % [(Time.get_ticks_msec() - t1) / 1000.0, not sh._asks.is_empty()]); if not sh._asks.is_empty(): sh.brain.stop()
	var e: Dictionary = d.talk[-1]; print("BORROW %.1f s %s | %s | %s" % [(Time.get_ticks_msec() - t0) / 1000.0, e.who, e.text, e.get("done", []).map(func(x): return [x.what, x.ok, x.text.left(70)])]); await secs(0.5); held = FileAccess.get_file_as_string(note); print("RECEIVED ", held, " borrowed ", seen[0], " times")
	var r := await sh.brain.desk.ask("look", {"title": "AK test window", "ocr": true, "image": true}); if r.has("image"): var f := FileAccess.open(out + "/borrow_window.jpg", FileAccess.WRITE); f.store_buffer(Marshalls.base64_to_raw(r.image)); f.close()
	OS.kill(pid); ok(e.who == "agent" and held.to_lower().ends_with("|hello from your agent") and int(held) > 0 and seen[0] > 0, "the borrowed mouse and keyboard did not do the job")

func _permit_check() -> void:
	## Who is asked, how often, and what full access changes. Only the questions are tested: no tool runs.
	var b := sh.brain; var asked := [0]; var reply := [true, false]; var on := func(q): if q.has("title"): asked[0] += 1; b.answer.call_deferred(q.id, reply[0], reply[1])
	b.permit.connect(on); b.set_full(true); b.set_full(false); var job := func(goal: String) -> Dictionary: return {"ok_for": {}, "alive": func(): return true, "goal": goal, "own": true}
	var c: Dictionary = job.call("write a note"); for k in ["screen", "control", "screen", "control"]: ok(await b._allowed(k, "desktop", c.goal, c), "not allowed after a yes")
	ok(asked[0] == 1, "asked %d times for one job" % asked[0]); ok(not b._ordered("Send", c), "sends unasked without full access")
	reply[0] = false; asked[0] = 0; c = job.call("x"); ok(not await b._allowed("screen", "desktop", "x", c) and not b.full(), "a no was not kept"); reply[0] = true; reply[1] = true; ok(await b._allowed("control", "desktop", "x", c) and b.full(), "Allow all did not switch on full access")
	asked[0] = 0; c = job.call("Rahul ko message bhejo"); for k in Brain.MAY: ok(await b._allowed(k, "desktop", "x", c), "full access refused " + k)
	ok(asked[0] == 0, "full access still asks"); ok(b._ordered("Send", c), "asks again for what the owner ordered"); ok(not b._ordered("Delete chat", c) and not b._ordered("Delete and send", c), "does what the owner did not order"); c.own = false; ok(not b._ordered("Send", c), "takes an agent's words for the owner's")
	c = job.call("report delete karo"); ok(b._ordered("Remove", c), "delete order not understood"); b.set_may("files", "off"); ok(not await b._allowed("files", "desktop", "x", c) and not b.full(), "Off is not kept"); b.set_full(false); ok(b.may.files == "off", "going back to asking switched something on"); b.set_may("files", "ask"); b.permit.disconnect(on); print("PERMIT ", b.may)

func _pause_check() -> void:
	## A pretended desktop job: the owner touches the mouse, is asked, continues once and stops once. No click or key is sent anywhere.
	var b := sh.brain; b.busy["desktop"] = 77; b._hands_on = true; await b._begin("desktop")
	for go_on in [true, false]:
		b._heard({"event": "user_input", "by": "click"}); ok(await wait(func(): return not sh._asks.is_empty(), 5.0), "not asked after a touch"); ok(b._paused and b.busy.has("desktop"), "the job did not wait"); ok(sh._asks[0].words == ["Stop", "Continue"], "wrong words")
		await secs(0.4); await snap("pause_ask"); main.companion.get_texture().get_image().save_png(out + "/pause_card.png"); sh.answer(go_on); await wait(func(): return not b._paused, 5.0); await secs(0.5)
		ok(b.busy.has("desktop") == go_on, "after %s the job is %s" % ["Continue" if go_on else "Stop", "running" if b.busy.has("desktop") else "over"])
		if go_on: main.companion.get_texture().get_image().save_png(out + "/pause_working.png")
	ok(not b._hands_on and not b._paused, "control was not given back"); print("PAUSE ", b.memory.of("desktop").talk.back().text)
