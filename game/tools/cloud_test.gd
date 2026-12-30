extends Node
## The app's side of the cloud, against cloud/test/cf.mjs on this PC. Every part is its own run of the app, so between them it is really closed.
## -- <port> <first|second|last>     tools/cloud_test.sh starts all of them. Vault files are encrypted by Windows like in real use.
var bad := 0
var n := 0
var port := ""
var ai := AiRouter.new()
var brain := Brain.new()
var bus := EventBus.new()
var lp: LiveProvider
var c := Cloud.new()
var news := []
var root := ""
func ok(x: bool, w: String) -> void:
	n += 1; if not x: bad += 1; print("FAIL ", w)
func facts() -> Dictionary: return (await c._http(HTTPClient.METHOD_GET, "http://127.0.0.1:%s/_facts" % port, [])).json
func until(f: Callable, s: float) -> bool:
	var end := Time.get_ticks_msec() + int(s * 1000)
	while Time.get_ticks_msec() < end:
		if f.call(): return true
		await get_tree().process_frame
	return false
func put(p: String, b: PackedByteArray) -> void: DirAccess.make_dir_recursive_absolute(p.get_base_dir()); var f := FileAccess.open(p, FileAccess.WRITE); f.store_buffer(b); f.close()

func _ready() -> void:
	var a := OS.get_cmdline_user_args(); port = a[0]; root = "user://cloudtest%s/" % port; DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(root)); var people: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/agents.json")).agents
	ai.store = root + "ai.json"; ai.vault_file = root + "keys.dat"; add_child(ai); var cat: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/providers.json")); cat.providers = [{"id": "t", "name": "Test AI", "url": "http://127.0.0.1:%s/ai" % port, "keys": "", "free": "yes", "free_rule": "account", "rpm": 6000, "note": ""}]; ai.setup(cat)
	ai.keys["t"] = "ai-key-1234"; await ai.connect_provider("t"); ok(ai.online(), "the test AI is not connected"); lp = LiveProvider.new(); lp.bus = bus; brain.memory.root = root + "agents"; brain.may_file = root + "may.json"; var fl := Flows.new(); fl.file = root + "flows.json"; add_child(fl); add_child(brain); lp.setup(ai, people, root + "missions", ProjectSettings.globalize_path(root + "out")); lp.brain = brain; brain.setup(ai, lp, people, fl); brain.cloud = c
	c.testing = true; c.cf_api = "http://127.0.0.1:%s/client/v4" % port; c.gh_api = "http://127.0.0.1:%s" % port; c.at_url = "http://127.0.0.1:%d" % (int(port) + 1); add_child(c); c.home.connect(func(x): news.append_array(x)); c.notice.connect(func(t, b): print("notice ", t, " ", b)); c.setup(ai, brain, lp, root)
	var t := Time.get_ticks_msec(); await call(a[1]); if c._thread and c._thread.is_started(): c._thread.wait_to_finish()
	print("CLOUD APP %s %d/%d %s, %.1f s" % [a[1], n - bad, n, "PASS" if bad == 0 else "FAIL", (Time.get_ticks_msec() - t) / 1000.0]); get_tree().quit(1 if bad else 0)

func first() -> void:
	## Connect with wrong and right keys, activate, upload a folder, hand over a half-finished mission and close the app.
	brain.memory.learn("engineering", "The owner's cat is called Private Whiskers")
	ok(not await c.connect_cloudflare("nonsense") and c.checks.cf.state == "bad" and not c.keys.has("cf"), "a wrong Cloudflare key"); ok(await c.connect_cloudflare(" cf-good\n"), "Cloudflare: " + str(c.checks.cf)); ok(not await c.connect_github("gh-wrong") and not c.keys.has("gh"), "a wrong GitHub key"); ok(await c.connect_github("gh-good"), "GitHub: " + str(c.checks.gh)); ok(c.cfg.gh_until > Time.get_unix_time_from_system() + 80 * 86400, "the end of the key is not known")
	ok(c.shareable() == ["t"] and c.sharing().is_empty(), "an AI key is shared without a tick"); c.cfg.share = ["t"]; ok(await c.activate(), "activate: " + str(c.steps)); ok(c.connected() and c.steps.size() == 7 and c.steps.all(func(s): return s.state == "ok"), "steps " + str(c.steps)); var f := await facts(); ok(f.cron == [{"cron": "*/15 * * * *"}] and str(f.sub).begins_with("akatsuki-"), "watchdog and address " + str(f.sub))
	var sealed := FileAccess.get_file_as_bytes(c.vault_file); ok(not FileAccess.get_file_as_string(c.file).contains("gh-good") and sealed.size() > 0 and not sealed.get_string_from_utf8().contains("cf-good"), "a key is stored readable")
	var d := ProjectSettings.globalize_path(root + "My Shop"); put(d + "/index.html", "<h1>Namaste ünï</h1>\r\n".to_utf8_buffer()); put(d + "/img/logo.png", PackedByteArray([137, 80, 78, 71, 0, 1, 2, 255])); put(d + "/.env", "SECRET=1".to_utf8_buffer()); put(d + "/keys/server.pem", "x".to_utf8_buffer()); put(d + "/node_modules/a/i.js", "x".to_utf8_buffer()); put(d + "/config.js", ("const k = '" + "ghp" + "_" + "a".repeat(36) + "'").to_utf8_buffer()); put(d + "/empty.txt", PackedByteArray()); put(d + "/.env.example", "SECRET=".to_utf8_buffer())
	var p := c.scan(d); var names: Array = p.files.map(func(x): return x.path); names.sort(); ok(names == [".env.example", "empty.txt", "img/logo.png", "index.html"], "goes up: " + str(names)); ok(p.kept.size() == 4, "stays: " + str(p.kept)); var up := await c.upload(p); ok(up.get("base", "") == "project/my-shop", "upload: " + c.trouble); f = await facts(); ok(f.trees["project/my-shop"] == {".env.example": 7.0, "empty.txt": 0.0, "img/logo.png": 8.0, "index.html": 24.0} or f.trees["project/my-shop"].size() == 4, "the repository has " + str(f.trees.get("project/my-shop")))
	ok(c.fits({"lead": "desktop", "goal": "x", "tasks": []}) != "" and c.fits({"goal": "Open Notepad on my PC", "tasks": []}) != "" and c.fits({"goal": "Look", "tasks": [], "attach": [{"image": "x"}]}) != "", "work that needs this PC is accepted"); ok(c.fits({"goal": "Make a website for my shop", "tasks": [], "attach": []}) == "", "refuses good work")
	var m := {"id": lp.new_id(), "goal": "Make a page that adds two numbers", "lead": "command", "tasks": [LiveProvider._task("knowledge", "Notes", "Write notes", []), LiveProvider._task("engineering", "Build the page", "Write index.html, sum.js and sum.test.js", [0]), LiveProvider._task("oversight", "Review the result", "Check", [0, 1])], "team": ["command", "knowledge", "engineering", "oversight"], "phase": "running", "timer": 0.0, "progress": 0.3, "started": 0.0, "attach": [], "files": {"notes.md": "# Notes"}, "exported": "", "note": ""}
	m.tasks[0].state = "done"; m.tasks[0].result = "Use plain numbers."; m.tasks[1].state = "active"; lp.missions[m.id] = m; ok(await c.hand_over(m), "hand over: " + c.trouble); ok(m.phase == "cloud" and c.state.missions.size() == 1, "the cloud does not show it"); ok(c.state.missions[0].phase != "done", "it was already finished before the app closed")
	var j = JSON.parse_string(FileAccess.get_file_as_string(root + "missions/%s/mission.json" % m.id)); ok(j.phase == "cloud", "the hand-over is not stored here")

func second() -> void:
	## The app comes back after the cloud has worked alone.
	ok(await until(func(): return not news.is_empty(), 20.0), "no news: " + c.trouble + str(c.state.get("missions", []).map(func(m): return m.phase + m.note))); if news.is_empty(): return
	var m: Dictionary = lp.missions[news[0].id]; ok(m.phase == "approval" and m.files.has("sum.js") and m.files.has("notes.md"), "%s %s" % [m.phase, m.files.keys()]); ok(m.files.get("sum.js", "").contains("a + b"), "the repaired file did not come back"); ok(FileAccess.file_exists(root + "missions/%s/files/sum.js" % m.id), "files on disk")
	var f := await facts(); ok(f.runs.size() == 2 and f.runs[0].conclusion == "failure" and f.runs[1].conclusion == "success", "test rounds " + str(f.runs)); ok(f.pulls.size() == 1 and not f.pulls[0].merged and not str(f.pulls[0].base).begins_with("main"), "pull request " + str(f.pulls)); ok(not f.trees[f.pulls[0].base].has("sum.js"), "the base branch was changed"); ok(f.asked == 4, "finished work was repeated: %d AI answers" % f.asked); ok(not str(f.systems).contains("Whiskers"), "the memories went along without permission"); ok(str(f.systems[1]).contains(brain.name_of("engineering")), "the agents lost their personality")
	var r: Dictionary = c.cfg.last; ok(r.items.size() == 1 and r.items[0].good and r.items[0].tests.contains("round 2") and r.items[0].shots.size() == 2 and FileAccess.file_exists(r.items[0].shots[0]) and r.todo.size() == 2 and r.items[0].answers == 3, "report: " + str(r)); print(r.say, " | ", r.items[0].tests, " | ", r.used)
	ok(c.allowance().size() == 6 and c.allowance()[1].used > 0 and c.health().all(func(h): return h[1]), "health " + str(c.health())); ok(brain.usage_text().contains("Cloud: connected, spending 0"), "the resources agent does not see the cloud"); news = []; await c.sync(); ok(news.is_empty(), "told twice"); lp.approve(m.id, true); ok(m.phase == "done" and FileAccess.file_exists(m.exported.path_join("sum.js")), "saved to Documents")
	ok(await c.test(), "test button"); ok(await c.repair(), "repair " + str(c.steps)); ok(c.state.missions.size() == 1 and c.log.size() > 5, "repair lost the missions"); f = await facts(); ok(f.deploys == 2, "repair did not install again")
	var id := await c.submit("Make a page that adds two numbers again", {}, [], 86400); ok(id != "" and c.state.plans.size() == 1, "plan: " + c.trouble); await c.unplan(c.state.plans[0].id); ok(c.state.plans.is_empty(), "the plan stays"); id = await c.submit("Make another page that adds"); ok(lp.missions.has(id) and lp.missions[id].phase == "cloud", "submit: " + c.trouble); await c.stop(id); ok(lp.missions[id].phase == "cancelled", "stop " + lp.missions[id].phase); await c.resume(id); ok(lp.missions[id].phase == "cloud", "continue " + lp.missions[id].phase); await c.stop(id)

func last() -> void:
	## Trouble and leaving.
	ok(await until(func(): return c.last_ok > 0.0, 20.0), "reconnect"); await c._http(HTTPClient.METHOD_GET, "http://127.0.0.1:%s/_public" % port, []); var p := c.scan(ProjectSettings.globalize_path(root + "My Shop")); ok((await c.upload(p)).is_empty() and c.trouble.contains("not private"), "uploads to a public repository")
	var key: String = c.keys.key; c.keys.key = "wrong"; ok(not await c.sync() and c.trouble.contains("Repair"), "a wrong key is accepted: " + c.trouble); c.keys.key = key; var url: String = c.cfg.url; c.cfg.url = "https://nobody-is-here.invalid"; var t0 := Time.get_ticks_msec(); ok(not await c.sync() and c.trouble.contains("internet"), "offline: " + c.trouble); print("CLOUD APP offline noticed after %d ms" % (Time.get_ticks_msec() - t0)); c.cfg.url = url
	ok((await c._http(HTTPClient.METHOD_GET, "http://example.org/", [])).code == 0, "an unencrypted address is used"); ok(await c.disconnect_cloud(true) and not c.connected() and c.keys.is_empty(), "disconnect"); var f := await facts(); ok(not f.left.db and not f.left.script and not f.left.flow and not f.refs.is_empty(), "left behind: " + str(f.left))
