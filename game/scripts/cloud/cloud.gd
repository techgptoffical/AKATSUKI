class_name Cloud
extends Node
## The owner's side of the cloud engine: connects their own free accounts, installs the engine there through the official APIs, hands
## missions over, and brings the results home. Nothing leaves this PC before the owner presses Activate or Hand over. See docs/CLOUD.md.
signal changed
signal notice(text: String, bad: bool)
signal home(news: Array)          # finished, paused or stopped missions the owner has not seen yet
const NAME := "akatsuki-cloud"
const FLOW := "akatsuki-mission"
const REPO := "akatsuki-cloud"
const ROLES := ["command", "engineering", "knowledge", "research", "automation", "creative", "evolution", "oversight", "recovery"]
const LEFT_OUT := ["node_modules", ".git", ".github", ".godot", ".venv", "venv", "env", "__pycache__", "build", "dist", "out", "target", "bin", "obj", ".next", ".cache", ".idea", ".vs", ".vscode", ".import", "coverage"]
const SECRET_NAMES := "(?i)(^\\.env(\\.(?!example|sample|template).*)?$|\\.(pem|key|pfx|p12|jks|keystore|kdbx|ovpn|sqlite3?|db)$|^id_(rsa|dsa|ecdsa|ed25519)|^(credentials|secrets?|service-?account)[^/]*\\.(json|ya?ml|toml|txt)$|^\\.(npmrc|pypirc|netrc|htpasswd|git-credentials)$|wallet)"
const SECRET_TEXT := "(-----BEGIN [A-Z ]*PRIVATE KEY|\\bAKIA[0-9A-Z]{16}\\b|\\bgh[pousr]_[A-Za-z0-9]{30,}|\\bgithub_pat_[A-Za-z0-9_]{30,}|\\bsk-[A-Za-z0-9_-]{20,}|\\bAIza[0-9A-Za-z_-]{35}|\\bxox[baprs]-[A-Za-z0-9-]{10,}|\\bgsk_[A-Za-z0-9]{30,}|\\bnvapi-[A-Za-z0-9_-]{20,}|\\bhf_[A-Za-z0-9]{30,}|\\b[rs]k_live_[A-Za-z0-9]{16,})"
var cf_api := "https://api.cloudflare.com/client/v4"
var gh_api := "https://api.github.com"
var at_url := "https://%s.%s.workers.dev"
var testing := false              # only the app's own checks set this: stand-in services on this PC
var file := "user://cloud.json"
var vault_file := "user://cloud.dat"
var cfg := {"on": false, "account": "", "account_name": "", "db": "", "sub": "", "url": "", "repo": "", "login": "", "gh_until": 0.0, "share": [], "memory": false, "told": {}, "learnt": 0, "projects": [], "version": 0, "engine": "", "last": {}, "wide": 0}
var keys := {}                    # cf, gh, key: encrypted by Windows on disk, in memory only while the app runs
var accounts := []
var state := {}                   # the last answer of the engine
var log := []
var checks := {"cf": {}, "gh": {}}
var steps := []                   # what the installation is doing: {name, state, text}
var busy := ""
var trouble := ""
var last_ok := 0.0
var watched := ""                # a mission whose browser is on the screen: its state is asked for more often
var ai: AiRouter
var brain: Brain
var provider: LiveProvider
var _t := 0.0
var _after := 0
var _syncing := false
var _thread: Thread
var _root := "user://cloud"

func setup(router: AiRouter, b: Brain, p: LiveProvider, root := "user://") -> void:
	ai = router; brain = b; provider = p; file = root + "cloud.json"; vault_file = root + "cloud.dat"; _root = root + "cloud"
	if FileAccess.file_exists(file):
		var d = JSON.parse_string(FileAccess.get_file_as_string(file))
		if d is Dictionary:
			for k in cfg: if d.has(k) and (typeof(d[k]) == typeof(cfg[k]) or (d[k] is float and cfg[k] is int)): cfg[k] = d[k]
	if FileAccess.file_exists(vault_file): _thread = Thread.new(); _thread.start(func(): var k := Vault.load_keys(vault_file); _opened.call_deferred(k))

func _opened(k: Dictionary) -> void:
	keys = k; changed.emit()
	if k.is_empty() and cfg.on: trouble = "Windows could not open the saved cloud keys. Connect the accounts again."; notice.emit(trouble, true)
	elif cfg.on: sync()
func _exit_tree() -> void: if _thread and _thread.is_started(): _thread.wait_to_finish()
func save() -> void: var f := FileAccess.open(file, FileAccess.WRITE); if f: f.store_string(JSON.stringify(cfg, "\t"))
func _seal() -> void:
	if _thread and _thread.is_started(): _thread.wait_to_finish()
	var k := keys.duplicate(); _thread = Thread.new(); _thread.start(func(): var ok := Vault.save(k, vault_file); _sealed.call_deferred(ok))
func _sealed(ok: bool) -> void: if not ok: notice.emit("Windows could not encrypt the cloud keys, so they were not saved. They work until you close the app.", true)
func connected() -> bool: return cfg.on and keys.has("key")
func live() -> Array: return state.get("missions", []).filter(func(m): return m.phase in ["planning", "running", "checking", "reporting"])

# --- pages the owner opens. Both services fill the form from the address -------------------------------------------------------------------
static func cloudflare_page() -> String:
	return "https://dash.cloudflare.com/profile/api-tokens?permissionGroupKeys=%s&accountId=*&zoneId=all&name=AKATSUKI%%20Cloud" % JSON.stringify([{"key": "workers_scripts", "type": "edit"}, {"key": "d1", "type": "edit"}, {"key": "account_settings", "type": "read"}]).uri_encode()
static func repo_page() -> String: return "https://github.com/new?name=%s&visibility=private&description=%s" % [REPO, "Workspace of my AKATSUKI agents".uri_encode()]
static func github_page() -> String: return "https://github.com/settings/personal-access-tokens/new?name=AKATSUKI%%20Cloud&description=%s&expires_in=90&contents=write&actions=write&workflows=write&pull_requests=write&plan=read" % "Lets my AKATSUKI agents work in the repositories I pick here.".uri_encode()

# --- requests -------------------------------------------------------------------------------------------------------------------------------
func _hide(s: String) -> String:
	for k in keys.values(): if str(k) != "": s = s.replace(str(k), "[key]")
	return s
func _http(method: int, url: String, heads: Array, body = null, secs := 40.0) -> Dictionary:
	if not url.begins_with("https://") and not (testing and url.begins_with("http://127.0.0.1:")): return {"code": 0, "text": "The address must start with https://"}
	var h := PackedStringArray(["User-Agent: AKATSUKI", "Accept: application/json"]); for x in heads: h.append(x)
	var raw := PackedByteArray()
	if body is PackedByteArray: raw = body
	elif body != null: raw = JSON.stringify(body).to_utf8_buffer(); h.append("Content-Type: application/json")
	var r: Array = await Net.fetch(url, h, method, raw, secs, 64 << 20, func() -> bool: return not is_inside_tree()); var head := {}
	if r.is_empty(): return {"code": 0, "text": "Stopped", "raw": PackedByteArray(), "head": head, "json": null}
	for l in r[2]: var c: int = l.find(":"); if c > 0: head[l.left(c).to_lower()] = l.substr(c + 1).strip_edges()
	var out := {"code": int(r[1]), "raw": r[3], "head": head, "json": null, "text": ""}
	if r[0] != HTTPRequest.RESULT_SUCCESS and not (r[0] == HTTPRequest.RESULT_REDIRECT_LIMIT_REACHED): out.code = 0; out.text = {HTTPRequest.RESULT_TIMEOUT: "No answer in time", HTTPRequest.RESULT_CANT_RESOLVE: "No internet, or the address does not exist yet", HTTPRequest.RESULT_CANT_CONNECT: "Could not connect"}.get(r[0], "Connection problem"); return out
	if "zip" not in str(head.get("content-type", "")): out.json = AiRouter._json((r[3] as PackedByteArray).get_string_from_utf8())
	if r[1] >= 400: out.text = _hide(_why(out.json, int(r[1])))
	return out
static func _why(j, code: int) -> String:
	if j is Dictionary:
		if j.get("errors") is Array and not j.errors.is_empty() and j.errors[0] is Dictionary: return "%s (%s)" % [str(j.errors[0].get("message", "Error")).left(200), j.errors[0].get("code", code)]
		for k in ["message", "text", "error"]: if j.get(k) is String and j[k] != "": return j[k].left(220)
	return "Error %d" % code
func _cf(method: int, path: String, body = null, heads := []) -> Dictionary: return await _http(method, cf_api + path, ["Authorization: Bearer " + str(keys.get("cf", ""))] + heads, body, 60.0)
func _gh(method: int, path: String, body = null) -> Dictionary: return await _http(method, gh_api + path, ["Authorization: Bearer " + str(keys.get("gh", "")), "X-GitHub-Api-Version: 2022-11-28"], body, 60.0)
func engine(method: int, path: String, body = null, secs := 40.0) -> Dictionary: return await _http(method, str(cfg.url) + path, ["Authorization: Bearer " + str(keys.get("key", ""))], body, secs)

# --- connecting the two accounts ------------------------------------------------------------------------------------------------------------
func connect_cloudflare(token: String) -> bool:
	token = token.strip_edges(); if token == "": return false
	var old: String = keys.get("cf", ""); keys["cf"] = token; checks.cf = {"state": "testing", "text": "Checking"}; changed.emit(); var r := await _cf(HTTPClient.METHOD_GET, "/accounts?per_page=50")
	if r.code != 200 or not r.json is Dictionary or r.json.get("result", []).is_empty():
		keys["cf"] = old; if old == "": keys.erase("cf")
		checks.cf = {"state": "bad", "text": {0: r.text, 200: "This key belongs to no account. Make it again with the button above.", 400: "This is not a Cloudflare key. Copy it again from the last page Cloudflare showed.", 401: "Cloudflare does not accept this key. Copy it again."}.get(r.code, r.text)}; changed.emit(); return false
	accounts = r.json.result.map(func(a): return {"id": a.id, "name": a.name}); if not accounts.any(func(a): return a.id == cfg.account): cfg.account = accounts[0].id
	return await _look_cloudflare()
func pick_account(id: String) -> void: cfg.account = id; cfg.db = ""; cfg.sub = ""; await _look_cloudflare()
func _look_cloudflare() -> bool:
	for a in accounts: if a.id == cfg.account: cfg.account_name = a.name
	var miss := []
	for p in [["/workers/scripts", "Workers Scripts"], ["/d1/database?per_page=1", "D1"]]: var x := await _cf(HTTPClient.METHOD_GET, "/accounts/%s%s" % [cfg.account, p[0]]); if x.code != 200: miss.append(p[1])
	if not miss.is_empty(): checks.cf = {"state": "bad", "text": "The key lacks permission for %s. Make it again with the button above and leave the ticks as they are." % " and ".join(miss)}; changed.emit(); return false
	checks.cf = {"state": "ok", "text": "Connected to %s" % cfg.account_name}; save(); _seal(); changed.emit(); return true

func connect_github(token: String) -> bool:
	token = token.strip_edges(); if token == "": return false
	var old: String = keys.get("gh", ""); keys["gh"] = token; checks.gh = {"state": "testing", "text": "Checking"}; changed.emit(); var bad := ""; var me := await _gh(HTTPClient.METHOD_GET, "/user")
	if me.code != 200: bad = {0: me.text, 401: "GitHub does not accept this key. Copy it again."}.get(me.code, me.text)
	else:
		var r := await _gh(HTTPClient.METHOD_GET, "/user/repos?per_page=100&affiliation=owner&sort=pushed"); var mine: Array = r.json.filter(func(x): return x.get("private", false) and x.get("permissions", {}).get("push", false)) if r.json is Array else []; var pick := mine.filter(func(x): return str(x.full_name).get_file() == REPO)
		if pick.is_empty(): bad = "The key works, but it cannot see the private repository %s. Create it with the first button, then edit the key: Repository access, Only select repositories, %s." % [REPO, REPO]
		else:
			cfg.wide = mine.size() - 1; cfg.repo = pick[0].full_name; cfg.login = me.json.login; var until: String = me.head.get("github-authentication-token-expiration", ""); cfg.gh_until = Time.get_unix_time_from_datetime_string(until.left(19).replace(" ", "T")) if until.length() >= 19 else 0.0
			for p in [["/actions/runs?per_page=1", "Actions"], ["/pulls?per_page=1", "Pull requests"]]: var x := await _gh(HTTPClient.METHOD_GET, "/repos/%s%s" % [cfg.repo, p[0]]); if x.code in [401, 403, 404]: bad = "The key lacks permission for %s. Make it again with the button and leave the settings as they are." % p[1]
			if bad == "": var w := await _gh(HTTPClient.METHOD_POST, "/repos/%s/git/blobs" % cfg.repo, {"content": "ok", "encoding": "utf-8"}); if w.code in [401, 403, 404]: bad = "The key may read but not write. Make it again with the button and leave the settings as they are."
	if bad != "":
		keys["gh"] = old; if old == "": keys.erase("gh")
		checks.gh = {"state": "bad", "text": bad}; changed.emit(); return false
	checks.gh = {"state": "ok", "text": "Connected to %s, private%s" % [cfg.repo, "" if cfg.wide == 0 else ". This key also opens %d other private repositories. Safer: make one for %s only" % [cfg.wide, REPO]]}; save(); _seal(); changed.emit(); return true

func shareable() -> Array:
	## Connected services that are free, need their own key and may therefore be used from the cloud. The keyless service counts by internet address, which in the cloud is shared with strangers, so it is not used there without a key.
	return ai.cfg.order.filter(func(id): return ai.info[id].free == "yes" and (ai.keys.has(id) or (testing and ai.open_door(id))))
func sharing() -> Array: return shareable().filter(func(id): return id in cfg.share)
func _models() -> Dictionary:
	var out := {}; var ok := sharing()
	for r in ROLES: out[r] = ai.plan_for(r).filter(func(c): return c[0] in ok and ai.models[c[0]].any(func(m): return m.id == c[1] and m.free)).slice(0, 6)
	return out
func _people() -> Dictionary:
	var out := {}; var r := RegEx.new(); r.compile("Today is [^.]*\\. ")
	for s in ROLES: var t := r.sub(brain.persona(s), ""); out[s] = {"name": brain.name_of(s), "system": t if cfg.memory else t.get_slice("\nWhat you remember:", 0)}
	return out

# --- installing -----------------------------------------------------------------------------------------------------------------------------
func _multipart(meta: Dictionary, code: String) -> Array:
	var b := "akatsuki%s" % Crypto.new().generate_random_bytes(12).hex_encode(); var s := "--%s\r\nContent-Disposition: form-data; name=\"metadata\"\r\nContent-Type: application/json\r\n\r\n%s\r\n--%s\r\nContent-Disposition: form-data; name=\"worker.js\"; filename=\"worker.js\"\r\nContent-Type: application/javascript+module\r\n\r\n%s\r\n--%s--\r\n" % [b, JSON.stringify(meta), b, code, b]; return [s.to_utf8_buffer(), "Content-Type: multipart/form-data; boundary=" + b]
func _source(n: String) -> String: return FileAccess.get_file_as_string("res://data/cloud/" + n).replace("\r\n", "\n")
func _step(n: String) -> void:
	for s in steps: if s.state == "now": s.state = "ok"
	steps.append({"name": n, "state": "now", "text": ""}); changed.emit()
func _fail(why: String) -> bool:
	if not steps.is_empty(): steps[-1].state = "bad"; steps[-1].text = why
	busy = ""; changed.emit(); return false

func activate() -> bool:
	## Every step can be repeated: what already exists is kept, so this is also the repair.
	if busy != "": return false
	if not keys.has("cf") or not keys.has("gh"): return false
	busy = "activate"; steps = []; trouble = ""; if not keys.has("key"): keys["key"] = Marshalls.raw_to_base64(Crypto.new().generate_random_bytes(32)).replace("+", "-").replace("/", "_").trim_suffix("="); _seal()
	var A := "/accounts/" + str(cfg.account); _step("Database"); var r := await _cf(HTTPClient.METHOD_GET, A + "/d1/database?per_page=100&name=" + NAME); if r.code != 200: return _fail(r.text)
	var have: Array = r.json.get("result", []).filter(func(d): return d.name == NAME)
	if have.is_empty():
		r = await _cf(HTTPClient.METHOD_POST, A + "/d1/database", {"name": NAME}); if r.code != 200: return _fail(r.text)
		cfg.db = r.json.result.uuid
	else: cfg.db = have[0].uuid
	_step("Private address"); r = await _cf(HTTPClient.METHOD_GET, A + "/workers/subdomain"); var sub: String = str(r.json.result.get("subdomain", "")) if r.code == 200 and r.json.get("result") is Dictionary else ""
	if sub == "":
		r = await _cf(HTTPClient.METHOD_PUT, A + "/workers/subdomain", {"subdomain": "akatsuki-" + Crypto.new().generate_random_bytes(4).hex_encode()}); if r.code != 200: return _fail(r.text)
		sub = r.json.result.subdomain
	cfg.sub = sub; cfg.url = at_url % [NAME, sub] if not testing else at_url
	_step("Cloud engine"); var code := _source("worker.js"); var share := sharing(); var list := []
	for id in share:
		var p: Dictionary = ai.info[id]; var o := {"id": id, "name": p.name, "url": ai.url_of(id), "rule": p.get("free_rule", "account")}; list.append(o)
		if p.has("max"): o["max"] = p.max
	var bind := [{"type": "d1", "name": "DB", "id": cfg.db}, {"type": "workflow", "name": "MISSION", "workflow_name": FLOW, "class_name": "Mission"}, {"type": "ai", "name": "AI"}, {"type": "browser", "name": "BROWSER"}, {"type": "secret_text", "name": "CLOUD_KEY", "text": keys.key}, {"type": "secret_text", "name": "GH_TOKEN", "text": keys.gh}, {"type": "plain_text", "name": "GH_LOGIN", "text": cfg.login}, {"type": "plain_text", "name": "PROVIDERS", "text": JSON.stringify(list)}]
	for id in share: bind.append({"type": "secret_text", "name": "KEY_" + id.to_upper(), "text": str(ai.keys.get(id, ""))} if not testing or ai.keys.has(id) else {"type": "plain_text", "name": "KEY_" + id.to_upper(), "text": ""})
	if testing: bind.append({"type": "plain_text", "name": "GH_API", "text": gh_api})
	var form := _multipart({"main_module": "worker.js", "compatibility_date": "2026-12-01", "bindings": bind, "observability": {"enabled": true}}, code); r = await _cf(HTTPClient.METHOD_PUT, "%s/workers/scripts/%s" % [A, NAME], form[0], [form[1]])
	if r.code in [400, 403] and "browser" in r.text.to_lower():      # an account without the browser service still gets everything else
		bind = bind.filter(func(b): return b.type != "browser"); form = _multipart({"main_module": "worker.js", "compatibility_date": "2026-12-01", "bindings": bind, "observability": {"enabled": true}}, code); r = await _cf(HTTPClient.METHOD_PUT, "%s/workers/scripts/%s" % [A, NAME], form[0], [form[1]])
	if r.code != 200: return _fail(r.text)
	_step("Workflow"); r = await _cf(HTTPClient.METHOD_PUT, "%s/workflows/%s" % [A, FLOW], {"class_name": "Mission", "script_name": NAME}); if r.code != 200: return _fail(r.text)
	r = await _cf(HTTPClient.METHOD_PUT, "%s/workers/scripts/%s/schedules" % [A, NAME], [{"cron": "*/15 * * * *"}]); if r.code != 200: return _fail(r.text)
	r = await _cf(HTTPClient.METHOD_POST, "%s/workers/scripts/%s/subdomain" % [A, NAME], {"enabled": true, "previews_enabled": false}); if r.code != 200: return _fail(r.text)
	_step("First contact"); var until := Time.get_ticks_msec() + 120000
	while true:                                                    # a new address needs up to a minute or two before the world knows it
		r = await engine(HTTPClient.METHOD_POST, "/setup", {}, 15.0); if r.code == 200: break
		if Time.get_ticks_msec() > until: return _fail("The new address does not answer yet (%s). Wait a few minutes, then press Repair." % (r.text if r.text != "" else str(r.code)))
		await get_tree().create_timer(3.0).timeout
	_step("Agents and models"); if not await push_config(): return _fail("The agents could not be sent. Press Repair to try again.")
	_step("Test"); r = await engine(HTTPClient.METHOD_POST, "/test?repo=" + str(cfg.repo), {}, 200.0)
	if r.code != 200 or not r.json is Dictionary: return _fail(r.text)
	if r.json.get("github") is Dictionary and not r.json.github.ok: return _fail("The cloud cannot write to %s, or it is not private." % cfg.repo)
	if not r.json.ai.ok: return _fail("No free AI service answered in the cloud: %s" % r.json.ai.text)
	steps[-1].state = "ok"; steps[-1].text = "Answered by " + str(r.json.ai.via); cfg.on = true; cfg.version = 1; cfg.engine = code.sha256_text(); save(); busy = ""; changed.emit(); await sync(); return true

func push_config() -> bool: var r := await engine(HTTPClient.METHOD_POST, "/config", {"people": _people(), "models": _models(), "kit": {"yml": _source("akatsuki.yml"), "sh": _source("check.sh")}, "fresh": true}); return r.code == 200
func repair() -> bool:
	## Installs everything again over what is there and wakes missions whose run died.
	if not await activate(): return false
	await engine(HTTPClient.METHOD_POST, "/sweep?now=1", {}); await sync(); return true
func old() -> bool: return connected() and str(cfg.engine) != "" and str(cfg.engine) != _source("worker.js").sha256_text()          # this app brings a newer engine
func view(id: String) -> Dictionary: var r := await engine(HTTPClient.METHOD_GET, "/mission/%s/view" % id, null, 15.0); return r.json if r.code == 200 and r.json is Dictionary else {}
func hands(id: String, on: bool) -> bool: return (await engine(HTTPClient.METHOD_POST, "/mission/%s/hands?on=%d" % [id, int(on)], {}, 15.0)).code == 200
func shot(id: String, n: int) -> String:
	## One recorded picture of the cloud browser, kept beside the mission so that it stays after the cloud has forgotten it.
	var dir := ProjectSettings.globalize_path(provider.root.path_join(id).path_join("browser")); var p := dir.path_join("%03d.jpg" % n); if FileAccess.file_exists(p): return p
	var r := await engine(HTTPClient.METHOD_GET, "/mission/%s/shot?n=%d" % [id, n], null, 20.0); if r.code != 200 or r.raw.size() < 100: return ""
	DirAccess.make_dir_recursive_absolute(dir); var f := FileAccess.open(p, FileAccess.WRITE); if f == null: return ""
	f.store_buffer(r.raw); f.close(); return p
func test() -> bool:
	busy = "test"; changed.emit(); var r := await engine(HTTPClient.METHOD_POST, "/test?repo=" + str(cfg.repo), {}, 200.0); busy = ""; var ok: bool = r.code == 200 and r.json is Dictionary and r.json.ai.ok and r.json.github.ok
	notice.emit("The cloud works. Answered by %s." % r.json.ai.via if ok else "The cloud test failed: %s" % (r.text if r.code != 200 else (r.json.ai.text if not r.json.ai.ok else "GitHub refused")), not ok); await sync(); return ok

func disconnect_cloud(clean: bool) -> bool:
	## clean: also delete the engine and its database from the owner's Cloudflare account. The GitHub repository is always kept.
	if clean:
		busy = "disconnect"; changed.emit(); var A := "/accounts/" + str(cfg.account); var bad := ""
		for p in ["%s/workflows/%s" % [A, FLOW], "%s/workers/scripts/%s?force=true" % [A, NAME], "%s/d1/database/%s" % [A, cfg.db]]: var r := await _cf(HTTPClient.METHOD_DELETE, p); if r.code not in [200, 404]: bad = r.text
		busy = ""; if bad != "": notice.emit("Cloudflare did not delete everything: %s" % bad, true); changed.emit(); return false
	for m in provider.missions.values(): if m.phase == "cloud": m.phase = "paused"; m["note"] = "The cloud was disconnected. Continue it here."; provider._save(m)
	keys = {}; _seal(); state = {}; log = []; _after = 0; steps = []; checks = {"cf": {}, "gh": {}}; for k in ["account", "account_name", "db", "sub", "url", "repo", "login", "engine"]: cfg[k] = ""
	cfg.on = false; cfg.gh_until = 0.0; cfg.told = {}; cfg.learnt = 0; cfg.projects = []; save(); changed.emit(); return true

# --- handing missions over ------------------------------------------------------------------------------------------------------------------
func fits(m: Dictionary) -> String:
	## "" when the cloud can do it, otherwise the reason in plain words.
	if m.get("lead", "") == "desktop": return "%s needs this computer, so this stays here." % brain.name_of("desktop")
	for t in m.get("tasks", []): if t.agent == "desktop" and t.state != "done": return "The step “%s” needs this computer." % t.name
	if m.get("attach", []).any(func(a): return a.has("image")): return "It has pictures attached, and the cloud cannot look at pictures."
	var r := RegEx.new(); r.compile("(?i)\\b(on|from|in|mere|mera|my|this)\\s+(my\\s+)?(pc|computer|laptop|desktop|downloads|screen)\\b|\\b(open|kholo)\\s+(notepad|calculator|chrome|whatsapp)\\b"); if r.search(str(m.goal)): return "It sounds like work on this computer, which is off then."
	return ""
static func slug(s: String) -> String: var r := RegEx.new(); r.compile("[^a-z0-9]+"); var o := r.sub(s.to_lower(), "-", true).trim_prefix("-").trim_suffix("-").left(32).trim_suffix("-"); return o if o != "" else "project"

func submit(goal: String, project := {}, attach := [], every := 0) -> String:
	## A new mission straight into the cloud. Returns its id, or "" with the reason in `trouble`. every: seconds between repeats, the first start is now.
	var m := {"id": provider.new_id(), "goal": goal.strip_edges(), "lead": "command", "tasks": [], "team": ["command"], "phase": "cloud", "timer": 0.0, "progress": 0.0, "started": 0.0, "attach": attach, "files": {}, "exported": "", "note": ""}
	if m.goal == "": return ""
	trouble = fits(m); if trouble != "": return ""
	if every > 0: return m.id if await _send(m, project, every) else ""
	provider.missions[m.id] = m; if await _send(m, project): return m.id
	provider.missions.erase(m.id); return ""
func hand_over(m: Dictionary, project := {}) -> bool:
	## A mission of this PC goes on in the cloud from its last finished step.
	trouble = fits(m); if trouble != "": return false
	if m.phase in ["planning", "briefing", "running"]: provider.halt_for_cloud(m)
	var was: String = m.phase; m.phase = "cloud"; if await _send(m, project): return true
	m.phase = "paused" if was in ["planning", "briefing", "running"] else was; m["note"] = trouble; provider._save(m); return false

func unplan(id: String) -> void: await engine(HTTPClient.METHOD_DELETE, "/plan/" + id); await sync()

func _send(m: Dictionary, project: Dictionary, every := 0) -> bool:
	if not connected(): trouble = "The cloud is not connected."; return false
	busy = "send"; changed.emit(); var p := project if not project.is_empty() else {"name": str(m.goal).left(40), "base": "project/%s-%s" % [slug(str(m.goal)), str(m.id).to_lower()], "existing": false}
	var tasks: Array = m.tasks.map(func(t): return {"agent": t.agent, "name": t.name, "brief": t.brief, "needs": t.needs, "state": "done" if t.state == "done" else "waiting", "result": t.result, "via": t.get("via", "")}); var files := {}; for f in m.files: files[f] = str(m.files[f])
	var body := {"id": m.id, "goal": m.goal, "title": p.name, "lead": m.get("lead", "command"), "tasks": tasks, "files": files, "attach": m.attach.filter(func(a): return a.has("text")).map(func(a): return {"name": a.name, "text": a.text}), "repo": cfg.repo, "base": p.base, "branch": "akatsuki/" + str(m.id), "existing": p.get("existing", false)}
	if every > 0: body["at"] = int(Time.get_unix_time_from_system()); body["every"] = every; body.id = "plan-" + Crypto.new().generate_random_bytes(5).hex_encode()
	var r := await engine(HTTPClient.METHOD_POST, "/mission", body, 60.0); busy = ""
	if r.code != 200: trouble = "The cloud did not take the mission: %s" % r.text; changed.emit(); return false
	if every > 0: await engine(HTTPClient.METHOD_POST, "/sweep", {}); await sync(); return true
	var back := await engine(HTTPClient.METHOD_GET, "/mission/" + str(m.id)); var got: Dictionary = back.json.get("mission", {}) if back.json is Dictionary else {}        # read it back before saying that the PC may be switched off
	if back.code != 200 or got.get("goal", "") != m.goal or got.get("tasks", []).size() < tasks.size() or back.json.get("files", {}).size() < files.size(): await engine(HTTPClient.METHOD_POST, "/mission/%s/stop" % m.id, {}); trouble = "The cloud did not store the mission completely, so it was not handed over."; changed.emit(); return false
	m["note"] = ""; m["cloud"] = {"base": p.base, "sent": Time.get_unix_time_from_system()}; provider._save(m); provider.bus.send("MissionHandedOver", m.id, "command", {"task": "Handed over to the cloud"})
	if not cfg.projects.any(func(x): return x.base == p.base): cfg.projects.push_front({"name": p.name, "base": p.base, "folder": p.get("folder", "")}); cfg.projects = cfg.projects.slice(0, 20); save()
	await sync(); changed.emit(); return true

func stop(id: String) -> void: await engine(HTTPClient.METHOD_POST, "/mission/%s/stop" % id, {}); await sync()
func resume(id: String) -> void:
	var r := await engine(HTTPClient.METHOD_POST, "/mission/%s/resume" % id, {}); if r.code != 200: notice.emit(r.text, true)
	else: cfg.told.erase(id); var m: Dictionary = provider.missions.get(id, {}); if not m.is_empty(): m.phase = "cloud"; provider._save(m)
	await sync()

# --- project folders ------------------------------------------------------------------------------------------------------------------------
func scan(folder: String) -> Dictionary:
	## What would be uploaded and what stays here, before anything is sent.
	var out := {"folder": folder, "name": folder.trim_suffix("/").get_file(), "files": [], "bytes": 0, "kept": [], "why": ""}; var names := RegEx.new(); names.compile(SECRET_NAMES); var words := RegEx.new(); words.compile(SECRET_TEXT); var todo := [""]
	while not todo.is_empty():
		var at: String = todo.pop_back(); var d := DirAccess.open(folder.path_join(at)); if d == null: continue
		d.include_hidden = true
		for s in d.get_directories():
			if s in LEFT_OUT or d.is_link(s): out.kept.append([at.path_join(s) + "/", "not needed"])
			else: todo.append(at.path_join(s))
		for f in d.get_files():
			var p := at.path_join(f); var h := FileAccess.open(folder.path_join(p), FileAccess.READ); if h == null or d.is_link(f): out.kept.append([p, "cannot be read"]); continue
			var size := h.get_length()
			if names.search(f): out.kept.append([p, "may hold a password or key"]); continue
			if size > 5_000_000: out.kept.append([p, "over 5 MB"]); continue
			var b := h.get_buffer(size); var text := not b.has(0)
			if text and words.search(b.get_string_from_utf8()): out.kept.append([p, "a key was found inside"]); continue
			out.files.append({"path": p, "size": size, "text": text and b.get_string_from_utf8().to_utf8_buffer() == b}); out.bytes += size
			if out.files.size() > 1500 or out.bytes > 40_000_000: out.why = "This folder is too large: at most 1,500 files and 40 MB."; return out
	if out.files.is_empty(): out.why = "There is nothing in this folder that can be uploaded."
	return out

func upload(plan: Dictionary) -> Dictionary:
	## Copies a scanned folder into its own branch of the private repository. Returns the project, or {} with the reason in `trouble`.
	var R := "/repos/" + str(cfg.repo); var base := "project/" + slug(plan.name); trouble = ""; busy = "upload"; changed.emit(); var see := await _gh(HTTPClient.METHOD_GET, R)
	if see.code != 200 or not see.json.get("private", false): busy = ""; trouble = "The repository is not private any more, so nothing was uploaded."; changed.emit(); return {}
	var head := await _gh(HTTPClient.METHOD_GET, "%s/git/ref/heads/%s" % [R, base])
	if head.code == 409: await _gh(HTTPClient.METHOD_PUT, R + "/contents/README.md", {"message": "Start", "content": Marshalls.utf8_to_base64("# AKATSUKI workspace\n")}); head = {"code": 404}
	var tree := ""; var part := []; var weight := 0; var n := 0; var last: int = plan.files.size() - 1
	for i in plan.files.size():
		var f: Dictionary = plan.files[i]; var b := FileAccess.get_file_as_bytes(plan.folder.path_join(f.path)); var e := {"path": f.path, "mode": "100755" if f.path.ends_with(".sh") else "100644", "type": "blob"}
		if f.text: e["content"] = b.get_string_from_utf8()
		else:
			var x := await _gh(HTTPClient.METHOD_POST, R + "/git/blobs", {"content": Marshalls.raw_to_base64(b), "encoding": "base64"}); if x.code != 201: return _no_upload(x.text)
			e["sha"] = x.json.sha
		part.append(e); weight += b.size() if f.text else 100; n += 1
		if part.size() >= 100 or weight > 1_500_000 or i == last:
			var body := {"tree": part}; if tree != "": body["base_tree"] = tree
			var t := await _gh(HTTPClient.METHOD_POST, R + "/git/trees", body); if t.code != 201: return _no_upload(t.text)
			tree = t.json.sha; part = []; weight = 0; busy = "upload %d of %d" % [n, plan.files.size()]; changed.emit()
	var c := await _gh(HTTPClient.METHOD_POST, R + "/git/commits", {"message": "Copy of the project from the owner's PC", "tree": tree, "parents": [head.json.object.sha] if head.code == 200 else []}); if c.code != 201: return _no_upload(c.text)
	var ref := await _gh(HTTPClient.METHOD_PATCH, "%s/git/refs/heads/%s" % [R, base], {"sha": c.json.sha}) if head.code == 200 else await _gh(HTTPClient.METHOD_POST, R + "/git/refs", {"ref": "refs/heads/" + base, "sha": c.json.sha}); if ref.code not in [200, 201]: return _no_upload(ref.text)
	var p := {"name": plan.name, "base": base, "folder": plan.folder, "existing": true}; cfg.projects = [p] + cfg.projects.filter(func(x): return x.base != base); save(); busy = ""; changed.emit(); return p
func _no_upload(why: String) -> Dictionary: busy = ""; trouble = "The upload stopped: %s" % why; changed.emit(); return {}

# --- bringing work home ---------------------------------------------------------------------------------------------------------------------
func sync() -> bool:
	if _syncing or not connected(): return false
	_syncing = true; var ok := false
	while true:
		var r := await engine(HTTPClient.METHOD_GET, "/state?after=%d&memory=%d" % [_after, int(cfg.learnt)])
		if r.code != 200 or not r.json is Dictionary:
			trouble = "No internet connection." if r.code == 0 else ("The cloud engine is missing or does not know this app. Press Repair." if r.code in [401, 403, 404] else ("Today's free allowance of the cloud is used up. It returns at midnight UTC." if r.code in [429, 1027] else "The cloud answered: %s" % r.text)); break
		ok = true; trouble = ""; last_ok = Time.get_unix_time_from_system(); state = r.json; log.append_array(state.log); for l in state.log: _after = maxi(_after, int(l.n))
		for f in state.memory: cfg.learnt = maxi(int(cfg.learnt), int(f.n)); if brain.people.has(f.agent): brain.memory.learn(f.agent, str(f.fact))
		if state.log.size() < 300: break
	log = log.slice(-3000); if ok: await _collect(); save()
	_syncing = false; changed.emit(); return ok

func _collect() -> void:
	var news := []
	for c in state.get("missions", []):
		var m: Dictionary = provider.missions.get(c.id, {})
		if not m.is_empty() and m.phase == "cloud": m["note"] = c.note; var all: Array = c.tasks; m.progress = float(all.filter(func(t): return t.state == "done").size()) / maxf(all.size(), 1.0); _mirror(m, all)
		var mark := "%s %d" % [c.phase, int(c.updated)]; if c.phase not in ["done", "paused", "stopped"] or cfg.told.get(c.id, "") == mark: continue
		if not m.is_empty() and m.phase != "cloud": cfg.told[c.id] = mark; continue                     # it goes on here, or the owner has already decided about it
		var full := await engine(HTTPClient.METHOD_GET, "/mission/" + str(c.id), null, 60.0); if full.code != 200: continue
		_import(c, full.json); c["shots"] = await _artifact(c) if c.checks.any(func(x): return x.get("artifact", 0) > 0) else []; cfg.told[c.id] = mark; if c.phase != "stopped": news.append(c)
	if not news.is_empty(): cfg.last = report(news); save(); home.emit(news)

func report(news: Array) -> Dictionary:
	## The briefing: facts the cloud and GitHub recorded, put into words here without any AI.
	var out := {"at": Time.get_datetime_string_from_system().replace("T", " ").left(16), "items": [], "todo": [], "used": [], "say": ""}; var done := news.filter(func(c): return c.phase == "done").size()
	for c in news:
		var m: Dictionary = provider.missions.get(c.id, {}); var l = c.checks[-1] if not c.checks.is_empty() else {}; var t := "No tests were run."; var good := false; var n: int = c.checks.size()
		if not l.is_empty():
			if not l.get("report") is Dictionary: t = "The test machine gave no result: %s." % str(l.get("why", "unknown")).trim_suffix(".")
			elif not l.report.get("tested", false): t = "This kind of project has no automatic tests, so nothing was proven."
			else: good = l.report.ok; t = "Tests %s in round %d: %s." % ["passed" if good else "still find faults", n, ", ".join(l.report.steps.map(func(s): return "%s %s" % [s.name, "passed" if s.ok else "FAILED"]))]
		var mins := 0.0; for x in c.checks: mins += float(x.get("minutes", 0.0))
		out.items.append({"id": c.id, "goal": c.goal, "phase": c.phase, "note": c.note, "tests": t, "good": good, "files": m.get("files", {}).keys(), "steps": c.tasks.filter(func(x): return x.state == "done").map(func(x): return "%s: %s" % [brain.name_of(x.agent), x.name]), "open": c.tasks.filter(func(x): return x.state != "done").map(func(x): return x.name), "shots": c.get("shots", []), "pr": c.pr.get("url", "") if c.get("pr") is Dictionary else "", "run": l.get("url", ""), "answers": c.get("calls", 0), "minutes": mins})
		if c.phase == "done": out.todo.append("Save the files of “%s” to Documents, or not" % str(c.goal).left(60)); if c.get("pr") is Dictionary and c.pr.get("url", "") != "": out.todo.append("Merge its changes on GitHub, or not. Nothing was merged")
		elif c.phase == "paused": out.todo.append("Continue “%s”, or not" % str(c.goal).left(60))
	for a in allowance(): out.used.append("%s %s: %d of %d %s" % [a.name, a.span, int(a.used), int(a.free), a.unit])
	out.say = "%d mission%s finished in the cloud%s. %s" % [done, "" if done == 1 else "s", ", %d paused" % (news.size() - done) if news.size() > done else "", ("One decision waits for you." if out.todo.size() == 1 else "%d decisions wait for you." % out.todo.size()) if not out.todo.is_empty() else "Nothing waits for you."]; return out

func _mirror(m: Dictionary, all: Array) -> void:
	## The cloud plans and repairs by itself, so the local copy follows it.
	if m.tasks.size() == all.size():
		for i in all.size(): m.tasks[i].state = "active" if all[i].state == "active" else all[i].state
	else: m.tasks = all.map(func(t): var x := LiveProvider._task(t.agent, t.name, "", []); x.state = t.state; x["via"] = t.via; return x)
	for t in m.tasks: if t.agent not in m.team: m.team.append(t.agent)

func _import(c: Dictionary, full: Dictionary) -> void:
	var g: Dictionary = full.mission; var m: Dictionary = provider.missions.get(c.id, {"id": c.id, "goal": g.goal, "lead": "command", "team": ["command"], "timer": 0.0, "started": 0.0, "attach": [], "exported": "", "files": {}, "tasks": []})
	m.tasks = g.tasks.map(func(t): var x := LiveProvider._task(t.agent, t.name, t.brief, t.needs.map(func(k): return int(k))); x.state = t.state if t.state == "done" else "waiting"; x.result = str(t.get("result", "")); x["via"] = str(t.get("via", "")); return x)
	for t in m.tasks: if t.agent not in m.team: m.team.append(t.agent)
	for f in full.files: var p := LiveProvider.safe_path(f); if p != "": m.files[p] = str(full.files[f])
	m["cloud"] = {"base": c.base, "branch": c.branch, "pr": c.pr, "checks": c.checks}; m["note"] = c.note; m.progress = 1.0 if c.phase == "done" else m.get("progress", 0.0); provider.missions[c.id] = m
	provider.bring_home(m, c.phase)

func _artifact(c: Dictionary) -> Array:
	## Test output and screenshots, unpacked next to the mission. Only plain files below that folder, nothing is opened or run.
	var r := await engine(HTTPClient.METHOD_GET, "/mission/%s/artifact" % c.id, null, 90.0); var out := []; if r.code != 200: return out
	var dir := ProjectSettings.globalize_path(provider.root.path_join(c.id).path_join("tests")); DirAccess.make_dir_recursive_absolute(dir); var z := dir.path_join("tests.zip"); var f := FileAccess.open(z, FileAccess.WRITE); if f == null: return out
	f.store_buffer(r.raw); f.close(); var a := ZIPReader.new(); if a.open(z) != OK: return out
	for n in a.get_files().slice(0, 200):
		var p := LiveProvider.safe_path(n); if n.ends_with("/") or p == "" or p.get_extension().to_lower() not in ["png", "txt", "json"]: continue
		var b := a.read_file(n); if b.size() > 20_000_000: continue
		DirAccess.make_dir_recursive_absolute(dir.path_join(p).get_base_dir()); var w := FileAccess.open(dir.path_join(p), FileAccess.WRITE); if w: w.store_buffer(b); w.close(); if p.ends_with(".png"): out.append(dir.path_join(p))
	a.close(); DirAccess.remove_absolute(z); return out

# --- what the resources agent watches ----------------------------------------------------------------------------------------------------------
func allowance() -> Array:
	## [{name, used, free, stop, unit, back}] from the engine's own count and GitHub's figure.
	var u: Dictionary = state.get("used", {}); var f: Dictionary = state.get("free", {}); var out := []; if f.is_empty(): return out
	for x in [["neurons", "Cloudflare AI", "neurons", "today"], ["steps", "Workflow steps", "steps", "today"], ["requests", "Cloud requests", "requests", "today"], ["rows_written", "Database writes", "rows", "today"], ["browser", "Cloud browser", "seconds", "today"], ["minutes", "GitHub test minutes", "minutes", "this month"]]:
		if not f.has(x[0]): continue                                # an older engine does not know it
		out.append({"id": x[0], "name": x[1], "used": float(u.get(x[0], 0.0)), "free": float(f[x[0]][0]), "stop": float(f[x[0]][1]), "unit": x[2], "span": x[3]})
	return out
func health() -> Array:
	## [name, ok, words] for each part.
	var now := Time.get_unix_time_from_system(); var out := [["Cloud engine", trouble == "" and last_ok > 0.0, "Answers" if trouble == "" and last_ok > 0.0 else (trouble if trouble != "" else "Not asked yet")]]; if state.is_empty(): return out
	var beat := now - float(state.get("beat", 0)); out.append(["Watchdog", beat < 2700.0 or now - float(state.get("beat", 0)) > 1e9, "Looks after missions every 15 minutes" if beat < 2700.0 else ("Starts within 15 minutes" if beat > 1e9 else "Last seen %s ago. Press Repair" % AiRouter.span(beat))])
	var rest: Dictionary = state.get("resting", {}); out.append(["Free AI", true, "%s%s" % ["Cloudflare AI" if sharing().is_empty() else "Cloudflare AI, " + ", ".join(sharing().map(func(id): return ai.info[id].name)), "" if rest.is_empty() else ". %d resting at a limit" % rest.size()]])
	var left := (float(cfg.gh_until) - now) / 86400.0; out.append(["GitHub", cfg.gh_until == 0.0 or left > 0.0, str(cfg.repo) + ("" if cfg.gh_until == 0.0 else (". The key works %d more days" % int(left) if left > 0.0 else ". The key has expired. Make a new one"))]); return out
func summary() -> String:
	## For the resources agent's report.
	if not connected(): return "Cloud: not connected.\n"
	var s := "Cloud: connected, spending 0. "; for a in allowance(): s += "%s %s: %d of %d free %s used, stops at %d. " % [a.name, a.span, int(a.used), int(a.free), a.unit, int(a.stop)]
	return s + "%d cloud missions running.\n" % live().size()

func _process(d: float) -> void:
	if not connected() or busy != "": return
	_t += d; if _t < ((5.0 if watched != "" else 20.0) if not live().is_empty() else 300.0): return
	_t = 0.0; sync()
