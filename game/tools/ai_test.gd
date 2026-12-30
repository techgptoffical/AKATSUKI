extends Node
## Checks the AI provider system against tools/fake_ai.py. Real services are never called. -- <port> <a|b>      a = keys, models, limits; b = missions. Both can run at once.
var fails := []
var part := "a"
var n := 0
func ok(c: bool, what: String) -> void: n += 1; if not c: fails.append(what); print("FAIL ", what)
func cat(ids: Array, port: String, extra := {}) -> Dictionary:
	var c: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/providers.json")); var ps := []
	for i in ids: var p := {"id": i, "name": i.capitalize(), "url": "http://127.0.0.1:%s/%s" % [port, i], "keys": "", "free": "no" if i == "paid" else "yes", "free_rule": "zero_price" if i == "router" else "account", "rpm": 6000, "note": ""}; p.merge(extra.get(i, {}), true); ps.append(p)
	c.providers = ps; return c
func router(ids: Array, port: String, extra := {}) -> AiRouter:
	var r := AiRouter.new(); r.store = "user://t_%s%d.json" % [part, n]; r.vault_file = "user://t_%s%d.dat" % [part, n]
	for f in [r.store, r.vault_file]: if FileAccess.file_exists(f): DirAccess.remove_absolute(ProjectSettings.globalize_path(f))
	add_child(r); r.setup(cat(ids, port, extra))
	for i in ids: r.keys[i] = "test-key"
	for i in ids: await r.connect_provider(i)
	return r
func hits(port: String) -> Dictionary: var q := HTTPRequest.new(); add_child(q); q.request("http://127.0.0.1:%s/stats" % port); var a: Array = await q.request_completed; q.queue_free(); return JSON.parse_string((a[3] as PackedByteArray).get_string_from_utf8())
func msg(t := "hello") -> Array: return [{"role": "user", "content": t}]

func _ready() -> void:
	if "--reach" in OS.get_cmdline_user_args(): await _reach(); return
	var port := OS.get_cmdline_user_args()[0]; part = OS.get_cmdline_user_args()[1]
	if part == "b": _missions(port); return
	if part == "c": _smooth(port); return
	var real: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/providers.json"))
	for w in ["groq", "openrouter", "nvidia", "gemini", "mistral", "cerebras", "huggingface", "openai", "anthropic", "deepseek", "github", "custom"]: ok(real.providers.any(func(p): return p.id == w), "catalogue has " + w)
	for p in real.providers: ok(p.url == "" or p.url.begins_with("https://"), "secure address for " + p.id)
	# vault
	var f := "user://t_vault.dat"; ok(Vault.save({"groq": "s3cret-key-éü"}, f), "vault saves"); var raw := FileAccess.get_file_as_string(f); ok("s3cret" not in raw and "s3cret" not in Marshalls.base64_to_raw(raw).get_string_from_ascii(), "key file is not readable"); ok(Vault.load_keys(f).get("groq", "") == "s3cret-key-éü", "vault opens")
	var h := FileAccess.open(f, FileAccess.WRITE); h.store_string("AAAA" + raw.substr(4)); h.close(); ok(Vault.load_keys(f).is_empty(), "damaged key file is refused"); Vault.save({}, f); ok(not FileAccess.file_exists(f), "empty vault removes the file")
	# discovery and model choice
	var r := await router(["good"], port); var ids := r.choices("good").map(func(m): return m.id); ok("llama-guard-4-12b" not in ids and "whisper-large" not in ids and ids.size() == 3, "non-chat models hidden")
	ok(r.plan_for("engineering")[0][1] == "qwen3-coder-30b", "coder chosen for engineering"); ok(r.plan_for("research")[0][1] == "gpt-oss-120b", "reasoner chosen for research"); ok(r.plan_for("research", true)[0][1] == "gemma-4-31b-it", "vision model chosen for images")
	r.pin("research", "good|gemma-4-31b-it"); ok(r.plan_for("research")[0][1] == "gemma-4-31b-it" and r.plan_for("research").size() == 3, "pinned model first, others as fallback")
	var a := await r.call_agent("research", msg()); ok(a.ok and a.model == "gemma-4-31b-it", "call works"); ok(r.used("good")["in"] == 100 and r.used("good").calls == 1, "usage counted"); ok(r.state.good.get("left_requests", 0.0) == 49.0, "limit read from headers")
	r.keys.good = "wrong"; await r.connect_provider("good"); ok(r.state.good.status == "error" and "wrong" not in r.state.good.text, "bad key reported without showing it"); ok(not r.online(), "bad key means offline")
	# zero spend
	r = await router(["paid", "router"], port); ok(r.choices("paid").is_empty(), "paid provider gives nothing by default"); ok(r.choices("router").map(func(m): return m.id) == ["open/free-70b:free"], "only zero-price free models")
	a = await r.call_agent("research", msg()); ok(a.ok and a.model == "open/free-70b:free", "free model used"); r.pin("research", "paid|paid-ultra-999b"); a = await r.call_agent("research", msg()); ok(a.ok and a.provider == "router", "pinned paid model is not used while paid is off")
	r.set_paid("paid", true); a = await r.call_agent("research", msg()); ok(a.provider == "paid", "paid works only after permission"); r.set_paid("paid", false); ok(r.plan_for("research").all(func(x): return x[0] != "paid"), "turning paid off removes it at once")
	# limits and fallback
	r = await router(["limited", "good"], port); a = await r.call_agent("command", msg()); ok(a.provider == "limited", "first in order used first"); a = await r.call_agent("command", msg("remember this") + [{"role": "assistant", "content": "ok"}] + msg("remember")); ok(a.ok and a.provider == "good" and a.text == "seen 3 messages", "limit switches provider and keeps the conversation"); ok(r.resting("limited", "big-reason-400b") > 3000.0, "rests as long as the service asked")
	var before: int = int((await hits(port)).hits.limited); await r.call_agent("command", msg()); ok(int((await hits(port)).hits.limited) == before, "a resting provider is not contacted")
	r = await router(["slow429"], port); var t0 := Time.get_ticks_msec(); var told := [false]; a = await r.call_agent("command", msg(), false, 60.0, func(_s): told[0] = true); ok(a.ok and told[0] and Time.get_ticks_msec() - t0 >= 3500, "queues until the limit resets"); r.cool["slow429"] = r.now() + 500.0; a = await r.call_agent("command", msg(), false, 5.0); ok(not a.ok and a.get("queued", false), "says so when the wait is too long")
	r = await router(["broken", "good"], port); a = await r.call_agent("command", msg()); ok(a.provider == "good", "server error falls back")
	r = await router(["bounce"], port); ok(r.state.bounce.status == "error" and not (await hits(port)).hits.has("thief"), "key is not forwarded by a redirect")
	r = await router(["hang"], port); var box := [null]; var go := func(): box[0] = await r.call_agent("command", msg())
	go.call(); await get_tree().create_timer(0.6).timeout; r.halt(); await get_tree().create_timer(0.2).timeout; ok(box[0] != null and box[0].get("stopped", false), "emergency stop ends a running call")
	for u in ["http://example.com/v1", "ftp://x", "https://", "https://a b", "http://127.0.0.1.evil.com/v1"]: ok(not AiRouter.url_ok(u), "address refused: " + u)
	ok(is_equal_approx(AiRouter.seconds("2m59.5s"), 179.5) and is_equal_approx(AiRouter.seconds("120ms"), 0.12) and AiRouter.seconds("30") == 30.0, "reset times read")
	# closing and reopening the app keeps the key and the choices
	var one := AiRouter.new(); one.store = "user://t_re.json"; one.vault_file = "user://t_re.dat"; add_child(one); one.setup(cat(["good"], port)); one.set_key("good", " test-key "); one.pin("research", "good|gemma-4-31b-it"); await _until(func(): return FileAccess.file_exists("user://t_re.dat"), 20.0); one.queue_free(); await get_tree().process_frame; await get_tree().process_frame
	var two := AiRouter.new(); two.store = "user://t_re.json"; two.vault_file = "user://t_re.dat"; add_child(two); two.setup(cat(["good"], port)); await _until(func(): return two.online(), 20.0); ok(two.online() and two.plan_for("research")[0][1] == "gemma-4-31b-it", "saved key and choices return after a restart"); ok("test-key" not in FileAccess.get_file_as_string("user://t_re.json"), "settings file holds no key"); two.set_key("good", ""); await _until(func(): return not FileAccess.file_exists("user://t_re.dat"), 20.0); ok(not FileAccess.file_exists("user://t_re.dat"), "removing the key deletes it from disk")
	_end()

var gap := 0
var _was := 0
func _process(_d: float) -> void:
	var t := Time.get_ticks_msec(); gap = maxi(gap, t - _was); _was = t
static func kinds(a: Array) -> int:
	var o := {}
	for v in a: o[v] = 1
	return o.size()

func _smooth(port: String) -> void:
	## The app must never stand still for a service, and every agent gets the model that suits it.
	var r := await router(["hang", "good"], port); var box := {}; var ask := func(k: String, slot: String, alive := Callable()) -> void: box[k] = await r.call_agent(slot, msg(), false, 60.0, Callable(), alive)
	var on := {"a": true, "b": true}; r.pin("desktop", "hang|hang-mini-8b"); r.pin("command", "hang|hang-70b"); ask.call("a", "desktop", func(): return on.a); ask.call("b", "command", func(): return on.b)
	await get_tree().create_timer(0.8).timeout; gap = 0; on.a = false; await get_tree().create_timer(0.3).timeout
	ok(box.has("a") and box.a.get("stopped", false) and not box.has("b"), "one agent stops, the other goes on"); ok(gap < 150, "stopping holds the app for %d ms" % gap)
	gap = 0; r.halt(); await get_tree().create_timer(0.3).timeout; ok(box.has("b") and gap < 150, "stopping everybody holds the app for %d ms" % gap)
	gap = 0; var x := await Net.fetch("http://127.0.0.1:%s/hang/chat/completions" % port, ["Authorization: Bearer test-key", "Content-Type: application/json"], HTTPClient.METHOD_POST, "{\"model\":\"hang-70b\",\"messages\":[{\"role\":\"user\",\"content\":\"a\"}]}".to_utf8_buffer(), 1.0); ok(x[0] == HTTPRequest.RESULT_TIMEOUT and gap < 150, "a service that never answers holds the app for %d ms" % gap)
	ok((await Net.fetch("http://127.0.0.1:9/", []))[0] == HTTPRequest.RESULT_CANT_CONNECT, "no service"); ok((await Net.fetch("https://no-such-host.invalid/", []))[0] == HTTPRequest.RESULT_CANT_RESOLVE, "no address"); ok(Net.parts("https://a.b:8443/c?d=/e#f") == [true, "a.b", 8443, "/c?d=/e"] and Net.parts("http://a.b?x=1") == [false, "a.b", 80, "/?x=1"], "addresses read")
	# told not to think long, in the words each model accepts, and remembered
	r = await router(["picky"], port, {"picky": {"calm": [{"reasoning": {"enabled": false}}, {"reasoning": {"effort": "low"}}]}}); var a := await r.call_agent("desktop", msg()); ok(a.ok and int(r.cfg.calm.get("picky|picky-70b", 0)) == 2 and int((await hits(port)).hits.picky) == 3, "a model that refuses the short way is asked the plain way"); await r.call_agent("desktop", msg()); ok(int((await hits(port)).hits.picky) == 4, "and that is remembered")
	# each to their own
	r = await router(["fastone", "deep", "good"], port); var pick := {}
	for s in AiRouter.TURN: pick[s] = "|".join(PackedStringArray(r.plan_for(s)[0]))
	ok(pick.command == "deep|deep-ultra-400b", "the leader thinks with the strongest: %s" % pick.command); ok("coder" in pick.engineering, "a coder for software: %s" % pick.engineering); ok(pick.desktop.begins_with("fastone"), "a quick one for the desktop: %s" % pick.desktop); ok(kinds(pick.values()) >= 5, "agents spread over models: %s" % pick)
	r.pin("desktop", "fastone|slow-flash-9b"); await r.call_agent("desktop", msg()); r.pin("desktop", ""); r.pin("recovery", "fastone|speed-flash-20b"); await r.call_agent("recovery", msg()); r.pin("recovery", "")
	ok(r.pace("fastone", "slow-flash-9b", true) > 2.4 and r.pace("fastone", "speed-flash-20b", true) < 1.5 and r.plan_for("desktop")[0][1] == "speed-flash-20b", "measured speed decides: %s" % [r.cfg.speed]); var way := r.plan_for("command").slice(0, 2).map(func(c): return c[0]); ok(kinds(way) == 2, "the way out leads to other services: %s" % [way])
	# a limit is passed without a word
	r = await router(["daily", "good"], port); var told := []; r.notice.connect(func(t, _b): told.append(t)); r.pin("command", "daily|d/one-70b"); a = await r.call_agent("command", msg()); ok(a.ok and a.provider == "good" and told.is_empty(), "the change at a limit makes no noise: %s" % [told]); ok(int((await hits(port)).hits.daily) == 1 and r.resting("daily", "d/two-70b") > 900.0, "an account limit rests the whole service")
	r = await router(["good"], port, {"good": {"rpm": 3}})
	for i in 3: await r.call_agent("command", msg())
	ok(r._room("good") > 50.0, "requests per minute are respected"); a = await r.call_agent("command", msg(), false, 1.0); ok(a.get("queued", false), "and never exceeded")
	_end()

func _missions(port: String) -> void:
	var r: AiRouter
	# files
	ok(LiveProvider.safe_path("../../a/../b.txt") == "a/b.txt" and LiveProvider.safe_path("C:\\Windows\\x.exe") == "C_/Windows/x.exe.txt" and LiveProvider.safe_path("con.txt") == "_con.txt" and LiveProvider.safe_path("/..") == "" and LiveProvider.safe_path("a.bat. ") == "a.bat.txt", "file paths made safe")
	var odd := LiveProvider.read_files("Text\n===FILE: index.html\n<p>a == b</p>\n===END===\n== FILE: css/style.css ==\nb{}\n===FILE: `notes.md`===\nx\n===END"); ok(odd == [["index.html", "<p>a == b</p>\n"], ["css/style.css", "b{}\n"], ["notes.md", "x\n"]], "files read when the marks are not closed: %s" % [odd])
	ok(LiveProvider.read_plan("nonsense").is_empty() and LiveProvider.read_plan('{"tasks":[{"agent":"hacker","needs":[5,0]}]}')[0].agent == "knowledge", "bad plans handled")
	# a complete mission, a stop, a pause with recovery, and a restart
	var tmp := OS.get_user_data_dir().path_join("t_out"); var wipe := _rm
	wipe.call(tmp); wipe.call(ProjectSettings.globalize_path("user://t_m")); var people: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/agents.json")).agents
	var mk := func(x: AiRouter) -> LiveProvider: var p := LiveProvider.new(); p.bus = EventBus.new(); p.setup(x, people, "user://t_m", tmp); var b := Brain.new(); add_child(b); b.memory.root = "user://t_m/agents"; b.may_file = "user://t_bmay.json"; p.brain = b; var f := Flows.new(); f.file = "user://t_bflows.json"; add_child(f); b.setup(x, p, people, f); return p
	r = await router(["good"], port); var p: LiveProvider = mk.call(r); var ev := []; p.bus.event.connect(func(e): ev.append(e)); p.attach = [{"name": "brief.txt", "text": "Blue"}]; var id := p.start("Build a page: hello?"); var m: Dictionary = p.missions[id]
	await _drive(p, func(): return m.phase == "approval", 25.0); ok(m.phase == "approval" and m.tasks.size() == 4 and m.tasks[-1].agent == "oversight", "mission planned, worked and reviewed"); ok(m.files.get("site/index.html", "") == "<h1>Hello world</h1>\n", "cut-off file is continued and joined: %s" % m.files); ok(m.files.has("evil/run.bat.txt") and m.files["evil/run.bat.txt"] == "del x\n", "unsafe file is made harmless"); ok(not DirAccess.dir_exists_absolute(tmp), "nothing exported before approval")
	p.approve(id, true); ok(m.phase == "done" and FileAccess.file_exists(m.exported.path_join("site/index.html")) and FileAccess.file_exists(m.exported.path_join("Team notes.md")), "approval exports the files"); ok(ev.all(func(e): return not e.simulated) and ev.any(func(e): return e.type == "MissionCompleted"), "real events are marked real"); ok(FileAccess.file_exists("user://t_m/history.jsonl"), "history written")
	id = p.start("Second"); await get_tree().create_timer(0.05).timeout; p.cancel(id); await get_tree().create_timer(0.5).timeout; ok(p.missions[id].phase == "cancelled" and p.missions[id].tasks.is_empty(), "stopped mission stays stopped")
	r = await router(["flaky"], port); p = mk.call(r); ev.clear(); p.bus.event.connect(func(e): ev.append(e)); id = p.start("Third"); m = p.missions[id]; await _drive(p, func(): return m.phase in ["paused", "approval"], 40.0); ok(m.phase == "paused" and ev.any(func(e): return e.type == "MissionFailed"), "bounded recovery, then pause: " + m.phase)
	var q: LiveProvider = mk.call(r); ok(q.missions.has(id) and q.missions[id].phase == "paused" and q.missions[id].tasks.size() == 4, "unfinished mission survives a restart"); ok(r.dead.is_empty(), "a refused request does not block the model"); await Net.fetch("http://127.0.0.1:%s/calm" % port, PackedStringArray(), HTTPClient.METHOD_GET, PackedByteArray(), 10.0); ok(q.resume(id), "resumes"); await _drive(q, func(): return q.missions[id].phase == "approval", 25.0); ok(q.missions[id].phase == "approval", "resumed mission finishes: %s %s" % [q.missions[id].phase, q.missions[id].get("note", "")])
	var lone := AiRouter.new(); lone.store = "user://t_bnone.json"; lone.vault_file = "user://t_bnone.dat"; add_child(lone); lone.setup(cat(["good"], port)); p = mk.call(lone); ev.clear(); p.bus.event.connect(func(e): ev.append(e)); id = p.start("No provider"); ok(id == "" and ev.is_empty() and p.missions.values().all(func(x): return x.goal != "No provider"), "without a provider no mission is pretended")
	wipe.call(tmp); wipe.call(ProjectSettings.globalize_path("user://t_m"))
	_end()

func _end() -> void:
	for left_ in DirAccess.get_files_at("user://"): if left_.begins_with("t_" + part) or (part == "a" and left_.begins_with("t_re")): DirAccess.remove_absolute(ProjectSettings.globalize_path("user://" + left_))
	print("AI TEST %s checks=%d fails=%d result=%s" % [part, n, fails.size(), "PASS" if fails.is_empty() else "FAIL"]); get_tree().quit(0 if fails.is_empty() else 1)

func _drive(p: LiveProvider, f: Callable, cap: float) -> void:
	var t := 0.0
	while t < cap and not f.call(): await get_tree().process_frame; var d := get_process_delta_time(); t += d; p.bus.clock += d; p.step(d * 4.0, func(_s): return true)

func _rm(p: String) -> void:
	if not p.contains("t_out") and not p.contains("t_m"): return
	for f in DirAccess.get_files_at(p) if DirAccess.dir_exists_absolute(p) else PackedStringArray(): DirAccess.remove_absolute(p.path_join(f))
	for d in DirAccess.get_directories_at(p) if DirAccess.dir_exists_absolute(p) else PackedStringArray(): _rm(p.path_join(d))
	DirAccess.remove_absolute(p)

func _until(f: Callable, secs: float) -> void:
	var end := Time.get_ticks_msec() + int(secs * 1000)
	while Time.get_ticks_msec() < end and not f.call(): await get_tree().process_frame

func _reach() -> void:
	## Contacts the real services with a key that is deliberately not valid: shows the address, the secure connection and error handling work. No chat is sent.
	var r := AiRouter.new(); r.store = "user://t_x.json"; r.vault_file = "user://t_x.dat"; add_child(r); r.setup(); var left := [0]
	for p in r.cat.providers:
		if p.url == "": continue
		r.keys[p.id] = "not-a-real-key"; left[0] += 1
		var go := func():
			await r.connect_provider(p.id); left[0] -= 1
		go.call()
	await _until(func(): return left[0] == 0, 45.0)
	for p in r.cat.providers:
		var c := r.choices(p.id); print("REACH %-12s %-8s %s | listed=%d free=%s" % [p.id, r.state[p.id].status, r.state[p.id].text, r.models[p.id].size(), c.map(func(m): return m.id)])
	for id in ["openrouter", "nvidia"]:
		for k in ["code", "reason", "write", "fast"]: print("PICK %s %s %s" % [id, k, r._rank(id, k, false).slice(0, 3)])
		print("PICK %s vision %s" % [id, r._rank(id, "reason", true).slice(0, 3)])
	get_tree().quit()
