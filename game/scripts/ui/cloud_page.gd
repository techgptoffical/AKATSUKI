class_name CloudPage
extends PanelContainer
## Connecting the owner's own free cloud in four steps, then one place for its state, its missions and what is left of the free allowance.
var sh: Shell
var cloud: Cloud
var _body: VBoxContainer
var _box: Composer
var _foot: VBoxContainer
var _where: OptionButton
var _when: OptionButton
var _seen := ""
var _at := 0                      # the wizard step that is open: 1 to 4
var _fields := {}
var _places := []
const WHEN := [["Now", 0], ["Every day at this time", 86400], ["Every week at this time", 604800]]

func setup(s: Shell, c: Cloud) -> void:
	sh = s; cloud = c; add_theme_stylebox_override("panel", StyleBoxEmpty.new()); hide(); _body = Ui.col(16); _foot = Ui.col(8); add_child(Ui.pad(Ui.col(16, [Ui.scroll(Ui.pad(_body, 0, 0, 16, 20)), _foot]), 36, 28, 28, 24)); cloud.changed.connect(func(): if visible: refresh())
	_box = Composer.new().setup(sh, "Give the cloud a mission. It goes on when this PC is off"); _box.slot = "command"; _box.sent.connect(_give); _where = OptionButton.new(); _when = OptionButton.new(); for w in WHEN: _when.add_item(w[0])
	for o in [_where, _when]: o.custom_minimum_size.x = 210; o.fit_to_longest_item = false; o.clip_text = true
	_foot.add_child(Ui.row(10, [Ui.label("Project", Ui.DIM, 13), _where, Ui.button("Add a folder of this PC", _folder, "quiet", "folder", "You see the exact list before anything is uploaded"), Ui.gap(), Ui.label("Start", Ui.DIM, 13), _when])); _foot.add_child(_box)

func open() -> void: _seen = ""; show(); _box.chips(); refresh()
func _typing() -> bool: return _fields.values().any(func(f): return is_instance_valid(f) and f.text != "")

func refresh() -> void:
	if not visible or cloud == null: return
	var key := "%s|%s|%s|%s|%s|%d|%s" % [cloud.cfg.on, cloud.busy, cloud.checks, cloud.steps, cloud.trouble, _at, cloud.cfg.share]
	if cloud.connected(): key += "|%s|%s|%s|%d" % [cloud.state.get("missions", []).map(func(m): return "%s%s%s" % [m.id, m.phase, m.updated]), cloud.state.get("used", {}), cloud.cfg.projects.size(), int(cloud.last_ok / 60.0)] + "|%d%d" % [cloud.log.size(), sh.sim.provider.missions.values().filter(func(m): return m.phase == "approval").size()]
	else: key += "|%s|%s|%s" % [cloud.keys.keys(), sh.ai.keys.keys(), cloud.cfg.repo]
	if key == _seen or (_typing() and cloud.busy == "" and not cloud.connected() and _seen.get_slice("|", 5) == key.get_slice("|", 5) and _seen != ""): return
	_seen = key; _fields = {}; Ui.clear(_body); _foot.visible = cloud.connected(); _body.size_flags_horizontal = SIZE_EXPAND_FILL
	if cloud.connected(): _dashboard()
	else: _wizard()

func _head(t: String, extra := []) -> void: var h := Ui.row(12, [Ui.title(t)]); extra.map(h.add_child); _body.add_child(h)

# --- the four steps -------------------------------------------------------------------------------------------------------------------------
func _done(n: int) -> bool:
	match n:
		1: return cloud.keys.has("cf") and cloud.checks.cf.get("state", "ok") == "ok"
		2: return cloud.keys.has("gh") and cloud.checks.gh.get("state", "ok") == "ok"
	return _done(1) and _done(2) if n == 3 else false

func _wizard() -> void:
	if _at == 0 or (_at < 4 and _at != 3 and _done(_at)): _at = 1 if not _done(1) else (2 if not _done(2) else maxi(_at, 3))
	if cloud.busy == "activate" or (not cloud.steps.is_empty() and _done(3)): _at = 4
	_head("Cloud"); var t := Ui.text("Your agents go on working while this PC is off. They think in your own free Cloudflare account and test their code in your own private GitHub repository. No card is needed and nothing is ever bought.", Ui.MID, 15); t.size_flags_horizontal = SIZE_FILL; t.custom_minimum_size.x = 760; _body.add_child(t)
	_step(1, "Connect Cloudflare", "Free account, no card. Your agents live here", _cloudflare); _step(2, "Connect GitHub", "Free account. Their code and tests go into one private repository", _github); _step(3, "Free AI", "Already included with Cloudflare. You can add your own free services", _ai); _step(4, "Activate Cloud", "Everything else is set up for you", _activate)
	_body.add_child(Ui.text("What stays here: work on this computer itself, such as opening apps or clicking, needs this PC to be on. The free amounts are limited each day. When one is used up, missions wait and go on by themselves. Nothing is charged as long as these accounts have no payment card.", Ui.DIM, 13))

func _step(n: int, title: String, sub: String, fill: Callable) -> void:
	var on := n == _at; var done: bool = _done(n) if n < 3 else (n == 3 and _at == 4); var num: Control = Ui.glyph("check", 20, Ui.GOOD) if done and not on else Ui.label(str(n), Ui.TXT if on else Ui.DIM, 15, 650); num.custom_minimum_size.x = 22; num.size_flags_vertical = SIZE_SHRINK_CENTER
	var line: String = {1: cloud.checks.cf.get("text", ""), 2: cloud.checks.gh.get("text", ""), 3: ", ".join(["Cloudflare AI"] + cloud.sharing().map(func(id): return sh.ai.info[id].name))}.get(n, "") if done and not on else sub
	var v := Ui.wide(Ui.col(1, [Ui.label(title, Ui.TXT if on or done else Ui.MID, 16, 600), Ui.label(line if line != "" else "Connected", Ui.DIM, 13)])); var h := Ui.row(14, [num, v]); var c := Ui.col(16, [h]); if done and not on and cloud.busy == "": h.add_child(Ui.button("Change", func(): _at = n; _seen = ""; _force(n), "quiet"))
	if on: fill.call(c)
	_body.add_child(Ui.card(c, 20, 0.06 if on else 0.025))
func _force(n: int) -> void:
	## Opens a finished step again.
	if n == 1: cloud.keys.erase("cf"); cloud.checks.cf = {}
	if n == 2: cloud.keys.erase("gh"); cloud.checks.gh = {}
	cloud.steps = []; refresh()

func _shots(list: Array) -> Control:
	## Small drawings of what the other site shows, with the button to press.
	var h := Ui.row(12)
	for i in list.size():
		var s: Array = list[i]; var bar := Ui.row(4, [Ui.dot(Ui.EDGE, 6), Ui.dot(Ui.EDGE, 6), Ui.dot(Ui.EDGE, 6), Ui.clip(Ui.label(s[0], Ui.DIM, 11))]); var v := Ui.col(7, [bar, Ui.rule()])
		for l in s[1]:
			if l.begins_with("!"): var b := PanelContainer.new(); b.add_theme_stylebox_override("panel", Ui.box(Color(1, 1, 1, 0.16), 11, Ui.ROUND, Ui.EDGE, 4)); b.add_child(Ui.label(l.substr(1), Ui.TXT, 12, 600)); b.size_flags_horizontal = SIZE_SHRINK_BEGIN; v.add_child(b)
			else: v.add_child(Ui.text(l, Ui.MID, 12))
		var p := Ui.card(v, 13, 0.02); p.size_flags_vertical = SIZE_EXPAND_FILL; var w := Ui.wide(Ui.col(6, [p, Ui.text("%d. %s" % [i + 1, s[2]], Ui.TXT, 13)])); w.size_flags_stretch_ratio = 1.0; h.add_child(w)
	return h

func _paste(c: Control, id: String, hint: String, fn: Callable) -> void:
	var f := LineEdit.new(); f.secret = true; f.placeholder_text = hint; f.size_flags_horizontal = SIZE_EXPAND_FILL; f.context_menu_enabled = true; _fields[id] = f; var go := func(): var t := f.text; f.clear(); if t.strip_edges() != "": fn.call(t)
	f.text_submitted.connect(func(_t): go.call()); c.add_child(Ui.row(8, [f, Ui.button("Connect", go, "solid", "key")])); var k: Dictionary = cloud.checks[id]
	if k.has("text"): c.add_child(Ui.text(k.text, {"bad": Ui.WARN, "ok": Ui.GOOD}.get(k.state, Ui.MID), 13))

func _cloudflare(c: Control) -> void:
	c.add_child(_shots([["dash.cloudflare.com", ["Create API Token", "Workers Scripts: Edit", "D1: Edit", "Account Settings: Read", "!Continue to summary"], "The page opens filled in. Go to the summary"], ["dash.cloudflare.com", ["API token summary", "AKATSUKI Cloud", "!Create Token"], "Create the key"], ["dash.cloudflare.com", ["Copy this token", "● ● ● ● ● ● ● ●", "!Copy"], "Copy it and paste it below"]]))
	c.add_child(Ui.row(8, [Ui.button("Open Cloudflare", func(): OS.shell_open(Cloud.cloudflare_page()), "", "link_out"), Ui.button("I have no account yet", func(): OS.shell_open("https://dash.cloudflare.com/sign-up"), "quiet")])); _paste(c, "cf", "Paste the Cloudflare key here", cloud.connect_cloudflare)
	c.add_child(Ui.text("The key is encrypted by Windows, stays on this PC and is sent only to Cloudflare.", Ui.DIM, 13))

func _github(c: Control) -> void:
	c.add_child(_shots([["github.com", ["Create a new repository", Cloud.REPO, "Private", "!Create repository"], "Create the private repository"], ["github.com", ["Repository access", "Only select repositories", "!" + Cloud.REPO], "Open the key page and pick only this repository"], ["github.com", ["Permissions are filled in", "● ● ● ● ● ● ● ●", "!Generate token"], "Create the key, copy it and paste it below"]]))
	c.add_child(Ui.row(8, [Ui.button("1. Create the repository", func(): OS.shell_open(Cloud.repo_page()), "", "link_out"), Ui.button("2. Create the key", func(): OS.shell_open(Cloud.github_page()), "", "link_out"), Ui.button("I have no account yet", func(): OS.shell_open("https://github.com/signup"), "quiet")])); _paste(c, "gh", "Paste the GitHub key here", cloud.connect_github)
	c.add_child(Ui.text("If you pick only that one repository, the key works nowhere else. It ends after 90 days. It is stored encrypted here and as a secret in your own Cloudflare account, so the agents can use it while this PC is off.", Ui.DIM, 13))

func _ai(c: Control) -> void:
	c.add_child(_line("Cloudflare AI", "Included in your free account, about 10,000 units a day", Ui.tag("Ready", Ui.GOOD))); var list := cloud.shareable()
	for id in list: c.add_child(_line(sh.ai.info[id].name, "Stores this key as a secret in your own Cloudflare account. Only free models are used", SettingsPage._switch(id in cloud.cfg.share, func(on): cloud.cfg.share = cloud.cfg.share.filter(func(x): return x != id) + ([id] if on else []); cloud.save())))
	if list.is_empty(): c.add_child(Ui.text("You can add free services with their own key in Settings, AI providers, and allow them here later. More services mean fewer waits.", Ui.MID, 13))
	c.add_child(_line("Let the agents take their memories along", "Off: only their role and the mission are sent", SettingsPage._switch(cloud.cfg.memory, func(on): cloud.cfg.memory = on; cloud.save()))); c.add_child(Ui.row(8, [Ui.gap(), Ui.button("AI providers", func(): sh.go("settings", "providers"), "quiet"), Ui.button("Continue", func(): _at = 4; refresh(), "solid")]))

func _activate(c: Control) -> void:
	if cloud.steps.is_empty(): c.add_child(Ui.text("This creates in your accounts: a small program, a workflow and a database named “%s” in Cloudflare (%s), and the test setup inside %s. You can remove the Cloudflare part here at any time." % [Cloud.NAME, cloud.cfg.account_name, cloud.cfg.repo], Ui.MID))
	for s in cloud.steps:
		var r := Ui.row(11, [Ui.glyph({"ok": "check", "now": "clock", "bad": "alert"}[s.state], 18, {"ok": Ui.GOOD, "now": Ui.INFO, "bad": Ui.WARN}[s.state]), Ui.label(s.name, Ui.TXT, 14, 550)]); c.add_child(r)
		if s.text != "": r.add_child(Ui.text(s.text, Ui.WARN if s.state == "bad" else Ui.DIM, 13))
	if cloud.accounts.size() > 1 and cloud.busy == "": _accounts(c)
	if cloud.busy == "": c.add_child(Ui.row(8, [Ui.gap(), Ui.button("Back", func(): _at = 3; cloud.steps = []; refresh(), "quiet"), Ui.button("Try again" if not cloud.steps.is_empty() else "Activate Cloud", cloud.activate, "solid", "cloud")]))

func _accounts(c: Control) -> void:
	var o := OptionButton.new(); c.add_child(_line("Cloudflare account", "This key can open more than one", o))
	for a in cloud.accounts:
		o.add_item(a.name); if a.id == cloud.cfg.account: o.select(o.item_count - 1)
	o.item_selected.connect(func(i): cloud.pick_account(cloud.accounts[i].id))

# --- connected ------------------------------------------------------------------------------------------------------------------------------
func _line(t: String, sub: String, c: Control) -> Control: var v := Ui.wide(Ui.col(1, [Ui.label(t, Ui.TXT, 14, 550), Ui.text(sub, Ui.DIM, 13)])); c.size_flags_vertical = SIZE_SHRINK_CENTER; return Ui.row(16, [v, c])
func _title(t: String) -> Control: return Ui.head(t)

func _dashboard() -> void:
	var good := cloud.trouble == "" and cloud.last_ok > 0.0; _head("Cloud", [Ui.tag("Cloud Connected" if good else ("Connecting" if cloud.trouble == "" else "Needs attention"), Ui.GOOD if good else Ui.WARN), Ui.gap(), Ui.button("Hand over and shut down", hand_over, "", "moon", "Moves the open missions of this PC into the cloud, checks that they arrived, then switches the PC off")])
	if cloud.trouble != "": _body.add_child(Ui.card(Ui.row(12, [Ui.glyph("alert", 18, Ui.WARN), Ui.text(cloud.trouble, Ui.TXT), Ui.button("Repair", cloud.repair, "", "refresh")]), 13))
	elif cloud.old() and cloud.busy == "": _body.add_child(Ui.card(Ui.row(12, [Ui.glyph("refresh", 18, Ui.TXT), Ui.text("This version of the app brings a newer cloud engine: agents can use a real browser, and you can watch it. Missions and settings stay.", Ui.TXT), Ui.button("Update the engine", cloud.repair, "solid")]), 13))
	if cloud.busy != "": _body.add_child(Ui.label({"activate": "Setting up", "test": "Testing", "send": "Handing over", "disconnect": "Removing"}.get(cloud.busy, cloud.busy.capitalize()) + ("" if cloud.steps.is_empty() or cloud.busy != "activate" else ": " + str(cloud.steps[-1].name)), Ui.INFO, 14, 550))
	var left := Ui.wide(Ui.col(10)); left.size_flags_stretch_ratio = 1.7; var right := Ui.wide(Ui.col(10)); _body.add_child(Ui.row(24, [left, right])); left.add_child(_title("Missions in the cloud")); var list: Array = cloud.state.get("missions", []).slice(0, 12)
	if list.is_empty(): left.add_child(Ui.text("None yet. Write one below, or open a mission and choose Run in the cloud.", Ui.MID))
	for m in list: left.add_child(_mission(m))
	for p in cloud.state.get("plans", []): left.add_child(Ui.card(_line(str(p.goal).left(90), "Next start %s, %s" % [_time(p.next), "every day" if p.every == 86400 else ("every week" if p.every else "once")], Ui.tool("trash", "Remove this plan", cloud.unplan.bind(p.id))), 13))
	if not cloud.log.is_empty():
		left.add_child(Ui.gap(1, 4)); left.add_child(_title("What the cloud did")); var v := Ui.col(9)
		for i in range(cloud.log.size() - 1, maxi(-1, cloud.log.size() - 13), -1): var l: Dictionary = cloud.log[i]; v.add_child(Ui.row(12, [Ui.label(_time(l.at), Ui.DIM, 12), Ui.text("%s %s%s" % [sh.brain.name_of(l.agent), l.type, "" if l.text == "" else ": " + sh.lives._names(str(l.text)).left(150)], Ui.MID, 13)]))
		left.add_child(Ui.card(v, 14))
	right.add_child(_title("Free allowance left")); var a := Ui.col(13); right.add_child(Ui.card(a, 15))
	for x in cloud.allowance():
		var rest: float = maxf(0.0, x.stop - x.used); a.add_child(Ui.col(5, [Ui.row(6, [Ui.label(x.name, Ui.TXT, 13, 550), Ui.gap(), Ui.label("%s %s %s" % [SettingsPage._n(rest), x.unit, x.span], Ui.MID, 13)]), _bar(rest / maxf(x.stop, 1.0))]))
	a.add_child(Ui.text("%s stops at 90 percent of each free amount. Missions then wait for the next day. Spent: 0. If one of these accounts has a payment card, remove it there, because this app cannot see what else uses the account." % sh.brain.name_of("resources"), Ui.DIM, 12)); right.add_child(Ui.gap(1, 4)); right.add_child(_title("Health")); var h := Ui.col(11); right.add_child(Ui.card(h, 15))
	for x in cloud.health(): h.add_child(Ui.row(10, [Ui.dot(Ui.GOOD if x[1] else Ui.WARN), Ui.wide(Ui.col(0, [Ui.label(x[0], Ui.TXT, 13, 550), Ui.text(x[2], Ui.DIM, 12)]))]))
	h.add_child(Ui.row(6, [Ui.button("Test", cloud.test, "", "check"), Ui.button("Repair", cloud.repair, "", "refresh")])); h.add_child(Ui.row(6, [Ui.button("Last report", func(): sh.briefing(cloud.cfg.last), "quiet"), Ui.button("Disconnect", _leave, "quiet")])); _fill()

func _bar(v: float) -> Control: return Ui.meter(v)
static func _time(at: float) -> String: var z := Time.get_time_zone_from_system(); var d := Time.get_datetime_dict_from_unix_time(int(at) + int(z.bias) * 60); return "%02d:%02d" % [d.hour, d.minute] if absf(at - Time.get_unix_time_from_system()) < 43200.0 else "%d.%d. %02d:%02d" % [d.day, d.month, d.hour, d.minute]

func _mission(m: Dictionary) -> Control:
	var live: bool = m.phase in ["planning", "running", "checking", "reporting"]; var words: String = {"planning": "Planning", "running": "Working", "checking": "Testing", "reporting": "Finishing", "done": "Completed", "paused": "Paused", "stopped": "Stopped"}.get(m.phase, m.phase); var now_ := "%d of %d steps" % [m.tasks.filter(func(t): return t.state == "done").size(), m.tasks.size()]
	for t in m.tasks: if t.state == "active": now_ = "%s: %s" % [sh.brain.name_of(t.agent), t.name]
	if not m.checks.is_empty() and m.checks[-1].get("report") is Dictionary: now_ += ", tests %s" % ("passed" if m.checks[-1].report.ok else "found faults")
	var r := _line(str(m.goal).replace("\n", " ").left(110), m.note if m.note != "" else now_, Ui.tag(words, Ui.GOOD if m.phase == "done" else (Ui.INFO if live else Ui.WARN)))
	if live: r.add_child(Ui.tool("stop", "Stop", cloud.stop.bind(m.id)))
	elif m.phase != "done": r.add_child(Ui.tool("play", "Continue", cloud.resume.bind(m.id)))
	if m.get("pr") is Dictionary and m.pr.get("url", "") != "": r.add_child(Ui.tool("link_out", "Show the changes on GitHub", func(): OS.shell_open(m.pr.url)))
	if sh.sim.provider.missions.get(m.id, {}).get("phase", "") == "approval": r.add_child(Ui.button("Look and save", func(): sh.open_mission(m.id), "solid"))
	elif sh.sim.provider.missions.has(m.id): r.add_child(Ui.tool("chevron_right", "Open", func(): sh.open_mission(m.id)))
	return Ui.card(r, 13)

func _fill() -> void:
	var was := _where.get_item_text(_where.selected) if _where.selected >= 0 else ""; _where.clear(); _places = [{}]; _where.add_item("New project")
	for p in cloud.cfg.projects: _where.add_item(p.name); _places.append({"name": p.name, "base": p.base, "folder": p.folder, "existing": true}); if p.name == was: _where.select(_where.item_count - 1)

func _give(t: String) -> void:
	var f: Array = sh.files; sh.files = []; sh.chips(); var every: int = WHEN[maxi(_when.selected, 0)][1]; var id := await cloud.submit(t, _places[maxi(_where.selected, 0)], f, every)
	if id == "": sh.files = f; sh.chips(); _box.input.text = t; sh.toast(cloud.trouble, true)
	else: _when.select(0); sh.toast("Planned. It starts by itself, also when this PC is off." if every else "The cloud has it. You can switch this PC off."); refresh()

func _folder() -> void: DisplayServer.file_dialog_show(Lang.say("Choose the project folder"), OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS), "", false, DisplayServer.FILE_DIALOG_MODE_OPEN_DIR, PackedStringArray(), func(ok, paths, _i): if ok: show_folder(paths[0]))
func show_folder(path: String) -> void:
	## Exactly what would leave this PC, before it does.
	var p := cloud.scan(path); if p.why != "": sh.toast(p.why, true); return
	var l := func(rows: Array, c: Color) -> Control: var v := Ui.col(3); rows.map(func(x): v.add_child(Ui.clip(Ui.label(x, c, 13)))); var s := Ui.scroll(Ui.pad(v, 0, 0, 12)); s.custom_minimum_size.y = 210; return s
	var a := Ui.wide(Ui.col(8, [Ui.label("Goes to your private repository: %d files, %s" % [p.files.size(), String.humanize_size(p.bytes)], Ui.TXT, 14, 600), l.call(p.files.map(func(f): return f.path), Ui.MID)])); var b := Ui.wide(Ui.col(8, [Ui.label("Stays on this PC: %d" % p.kept.size(), Ui.TXT, 14, 600), l.call(p.kept.map(func(k): return "%s  (%s)" % k), Ui.DIM)]))
	sh.sheet(Ui.col(18, [Ui.label("Upload “%s”?" % p.name, Ui.TXT, 18, 600), Ui.row(22, [a, b]), Ui.text("Only you and your agents can see %s. Your folder here is not changed. Files that look like passwords or keys are left out, but check the list yourself." % cloud.cfg.repo, Ui.MID, 13), Ui.row(8, [Ui.gap(), Ui.button("Cancel", sh.close_sheet), Ui.button("Upload", func(): sh.close_sheet(); _upload(p), "solid", "up")])]), 820)
func _upload(p: Dictionary) -> void:
	var r := await cloud.upload(p)
	if r.is_empty(): sh.toast(cloud.trouble, true)
	else: _fill(); _where.select(1); sh.toast("“%s” is in the cloud. Now write what the agents should do with it." % r.name)

func _leave() -> void:
	sh.sheet(Ui.col(16, [Ui.label("Disconnect the cloud?", Ui.TXT, 18, 600), Ui.text("Remove also deletes the program, the workflow and the database from your Cloudflare account. Missions that still run there stop, and you can continue them here. Your GitHub repository with the finished work is always kept.", Ui.MID), Ui.row(8, [Ui.gap(), Ui.button("Cancel", sh.close_sheet), Ui.button("Only disconnect here", func(): sh.close_sheet(); cloud.disconnect_cloud(false)), Ui.button("Remove and disconnect", func(): sh.close_sheet(); cloud.disconnect_cloud(true), "solid", "trash")])]), 600)

# --- the evening ----------------------------------------------------------------------------------------------------------------------------
func hand_over() -> void:
	## Moves what can go, says plainly what cannot, and offers to switch the PC off only after the cloud has shown the missions back.
	var open: Array = sh.sim.provider.missions.values().filter(func(m): return m.phase in ["planning", "briefing", "running", "paused"]); var picks := {}; var v := Ui.col(9)
	for m in open: var why := cloud.fits(m); var c := CheckBox.new(); c.disabled = why != ""; c.button_pressed = why == "" and m.phase != "paused"; picks[m.id] = c; v.add_child(_line(str(m.goal).left(80), why if why != "" else "%d of %d steps done here. The rest goes on in the cloud" % [m.tasks.filter(func(t): return t.state == "done").size(), m.tasks.size()], c))
	if open.is_empty(): v.add_child(Ui.text("There is no open mission on this PC. %s" % ("%d in the cloud go on without it." % cloud.live().size() if not cloud.live().is_empty() else "Nothing runs in the cloud either."), Ui.MID))
	var send := func(off: bool): var ids := picks.keys().filter(func(k): return picks[k].button_pressed); sh.close_sheet(); _move(ids, off)
	sh.sheet(Ui.col(16, [Ui.label("Hand over to the cloud", Ui.TXT, 18, 600), v, Ui.text("Goal, plan, finished files and attached text of the chosen missions are sent to your own cloud. %s" % estimate(open.size()), Ui.DIM, 13), Ui.row(8, [Ui.gap(), Ui.button("Cancel", sh.close_sheet), Ui.button("Hand over only", send.bind(false)), Ui.button("Hand over and shut down", send.bind(true), "solid", "moon")])]), 640)
func estimate(n: int) -> String: return "Estimate: about %d to %d AI answers and %d to %d test minutes." % [n * 4, n * 20, n * 2, n * 12] if n else ""

func _move(ids: Array, off: bool) -> void:
	var bad := []
	for id in ids: if not await cloud.hand_over(sh.sim.provider.missions[id]): bad.append(cloud.trouble)
	if not bad.is_empty(): sh.toast("%s The PC stays on." % bad[0], true); return
	var ok := await cloud.sync(); var n := cloud.live().size()
	if off and (not ok or not ids.all(func(id): return cloud.state.missions.any(func(m): return m.id == id))): sh.toast("The cloud does not show every mission yet, so the PC stays on.", true); return
	if not off: sh.toast("%d mission%s in the cloud. You can switch this PC off." % [n, "" if n == 1 else "s"]); refresh(); return
	sh.shut_down(n)
