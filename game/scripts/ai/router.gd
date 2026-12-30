class_name AiRouter
extends Node
## Provider infrastructure, looked after by the Resources agent: connects any number of OpenAI-compatible services, finds their models,
## picks one for each agent's kind of work, respects rate limits, falls back between providers and waits when every free option is used up.
## Rule that nothing here may break: a model that is not known to be free is never used unless the owner allowed paid use for that provider.
signal changed
signal notice(text: String, bad: bool)
const FILE := "user://ai.json"
const TIMEOUT := 180.0
var cat: Dictionary
var info := {}                    # provider id -> catalogue entry
var keys := {}
var cfg := {"on": {}, "paid": {}, "url": {}, "order": [], "agents": {}, "days": {}, "speed": {}, "calm": {}}      # speed: measured seconds per answer; calm: how a model is told not to think long
var models := {}                  # provider id -> [{id, free, vision, ctx}]
var state := {}                   # provider id -> {status, text, left, limit, until}
var cool := {}                    # provider or provider|model -> clock second until which it rests
var dead := {}                    # provider|model that the service refused outright
var store := FILE
var vault_file := Vault.FILE
var sealed_ok := true
var stop_id := 0                  # raised by the emergency stop: running calls give up
var marks := {}                   # provider -> times of the requests in the last minute
var bad := {}                     # provider|model -> failures in a row
var _thread: Thread
var _queue: Array[Callable] = []
var _rev := 0                     # raised when anything changes that the choice of models depends on
var _plans := {}
var _scores := {}
var _dirty := false

func setup(catalogue := {}) -> void:
	cat = catalogue if not catalogue.is_empty() else JSON.parse_string(FileAccess.get_file_as_string("res://data/providers.json"))
	for p in cat.providers: info[p.id] = p; state[p.id] = {"status": "off", "text": "Not connected"}; models[p.id] = []
	if FileAccess.file_exists(store):
		var d = JSON.parse_string(FileAccess.get_file_as_string(store))
		if d is Dictionary: for k in cfg: if d.has(k) and typeof(d[k]) == typeof(cfg[k]): cfg[k] = d[k]
	for p in cat.providers: if p.id not in cfg.order: cfg.order.append(p.id)
	cfg.order = cfg.order.filter(func(x): return info.has(x))
	for p in cat.providers: if open_door(p.id): connect_provider.call_deferred(p.id)
	if FileAccess.file_exists(vault_file): _bg(func(): var k := Vault.load_keys(vault_file); _opened.call_deferred(k))

func _bg(f: Callable) -> void:
	## One after the other, and never by making the app wait for the one before.
	_queue.append(f); _next_bg()
func _next_bg() -> void:
	if _queue.is_empty() or (_thread and _thread.is_alive()): return
	if _thread and _thread.is_started(): _thread.wait_to_finish()
	_thread = Thread.new(); _thread.start(_queue.pop_front())

func _opened(k: Dictionary) -> void:
	if k.is_empty(): notice.emit("Saved API keys could not be opened on this Windows account. Please enter them again.", true); return
	for id in k: if info.has(id) and not keys.has(id): keys[id] = str(k[id])
	for id in keys: if not open_door(id) or state[id].status != "ready": connect_provider(id)

func _exit_tree() -> void:
	if _thread and _thread.is_started(): _thread.wait_to_finish()
	for f in _queue: f.call()                            # a key entered a moment ago is still saved
	stop_id += 1; Net.close()

func save() -> void:
	_rev += 1; _write()
func _write() -> void:
	var f := FileAccess.open(store, FileAccess.WRITE)
	if f: f.store_string(JSON.stringify(cfg, "\t"))

func now() -> float: return Time.get_unix_time_from_system()
func today() -> String: return Time.get_date_string_from_system(true)
func url_of(id: String) -> String: return str(cfg.url.get(id, "")) if info[id].get("custom", false) else str(info[id].url)
func paid_ok(id: String) -> bool: return cfg.paid.get(id, false)
func open_door(id: String) -> bool: return info[id].get("keyless", false) and cfg.on.get(id, false)      # needs no key, and the owner switched it on
func has(id: String) -> bool: return keys.has(id) or open_door(id)
func usable(id: String) -> bool: return has(id) and cfg.on.get(id, true) and info[id].free != "gone" and state[id].status in ["ready", "busy"]
func ready_ids() -> Array: return cfg.order.filter(func(id): return usable(id) and not choices(id).is_empty())
func online() -> bool: return not ready_ids().is_empty()

static func url_ok(u: String) -> bool:
	## Keys only ever travel encrypted. Plain http is accepted for this computer alone.
	if u.begins_with("https://") and u.length() > 11 and " " not in u: return true
	for h in ["http://127.0.0.1:", "http://localhost:"]: if u.begins_with(h): return true
	return false

func set_key(id: String, key: String) -> void:
	key = key.strip_edges()
	if key == "": keys.erase(id); models[id] = []; state[id] = {"status": "off", "text": "Not connected"}
	else: keys[id] = key; cfg.on[id] = true; dead.clear(); bad.clear(); cool.erase(id)
	save(); var copy := keys.duplicate(); var file := vault_file
	_bg(func(): var ok := Vault.save(copy, file); _sealed.call_deferred(ok))
	changed.emit()
	if key != "": connect_provider(id)

func _sealed(ok: bool) -> void:
	sealed_ok = ok
	if not ok: notice.emit("Windows could not encrypt the key, so it was not saved. It works until you close the app.", true)
	changed.emit()

func set_on(id: String, on: bool) -> void:
	cfg.on[id] = on; save()
	if info[id].get("keyless", false) and not keys.has(id):
		if on: connect_provider(id)
		else: models[id] = []; state[id] = {"status": "off", "text": "Not connected"}
	changed.emit()
func set_paid(id: String, on: bool) -> void: cfg.paid[id] = on; save(); changed.emit()
func set_url(id: String, u: String) -> void: cfg.url[id] = u.strip_edges().trim_suffix("/").trim_suffix("/chat/completions"); save()
func move(id: String, by: int) -> void: var i: int = cfg.order.find(id); var j := clampi(i + by, 0, cfg.order.size() - 1); cfg.order.remove_at(i); cfg.order.insert(j, id); save(); changed.emit()
func pin(slot: String, choice: String) -> void:
	if choice == "": cfg.agents.erase(slot)
	else: cfg.agents[slot] = choice
	save(); changed.emit()

# --- requests -------------------------------------------------------------------------------------------------------------------------
func _heads(id: String, listing: bool) -> PackedStringArray:
	var h := PackedStringArray(["Content-Type: application/json", "Accept: application/json"]); var p: Dictionary = info[id]
	if not keys.has(id): return h
	if listing and p.has("key_header"): h.append("%s: %s" % [p.key_header, keys[id]])
	else: h.append("Authorization: Bearer " + keys[id])
	for k in p.get("headers", {}): h.append("%s: %s" % [k, p.headers[k]])
	return h

func _http(id: String, path: String, body = null, secs := TIMEOUT, form := "", gone := Callable()) -> Dictionary:
	var u := url_of(id)
	if not url_ok(u): return {"code": 0, "text": "The address must start with https://"}
	var heads := _heads(id, body == null); var raw_body: PackedByteArray = PackedByteArray() if body == null else (body if body is PackedByteArray else JSON.stringify(body).to_utf8_buffer())
	if form != "": heads[0] = "Content-Type: multipart/form-data; boundary=" + form
	var mine := stop_id; var out := {"code": -1, "text": "Stopped"}; var over := func() -> bool: return mine != stop_id or (gone.is_valid() and gone.call())
	var r: Array = await Net.fetch(u + path, heads, HTTPClient.METHOD_GET if body == null else HTTPClient.METHOD_POST, raw_body, secs, 24 << 20, over)           # no redirects: a key is never forwarded elsewhere
	if not r.is_empty():
		var raw := (r[3] as PackedByteArray).get_string_from_utf8(); var head := {}
		for line in r[2]: var c: int = line.find(":"); if c > 0: head[line.left(c).to_lower()] = line.substr(c + 1).strip_edges()
		out = {"code": int(r[1]), "raw": raw, "json": _json(raw), "head": head, "text": ""}
		if r[0] == HTTPRequest.RESULT_REDIRECT_LIMIT_REACHED or (r[1] >= 300 and r[1] < 400): out.code = 0; out.text = "The address redirects elsewhere, so the key was not sent on"
		elif r[0] != HTTPRequest.RESULT_SUCCESS: out.code = 0; out.text = {HTTPRequest.RESULT_TIMEOUT: "No answer in time", HTTPRequest.RESULT_CANT_RESOLVE: "Address not found. Check the internet connection", HTTPRequest.RESULT_CANT_CONNECT: "Could not connect", HTTPRequest.RESULT_TLS_HANDSHAKE_ERROR: "Secure connection failed"}.get(r[0], "Connection problem")
		elif r[1] >= 400: out.text = _why(out.json, raw)
	if keys.has(id): out.text = str(out.text).replace(keys[id], "[key]")
	return out

static func _json(s: String): var j := JSON.new(); return j.data if j.parse(s) == OK else null
static func _why(j, raw: String) -> String:
	var e = j[0] if j is Array and not j.is_empty() else j
	if e is Dictionary:
		var x = e.get("error", e)
		if x is Dictionary: x = x.get("message", x.get("detail", ""))
		if x is String and x != "": return x.left(220)
		for k in ["message", "detail"]: if e.get(k) is String: return e[k].left(220)
	return raw.strip_edges().left(160) if not raw.begins_with("<") else "The service returned an error page"

func halt() -> void: stop_id += 1

# --- connecting and models ------------------------------------------------------------------------------------------------------------
func connect_provider(id: String) -> bool:
	if not has(id) or info[id].free == "gone": return false
	state[id] = {"status": "testing", "text": "Testing"}; changed.emit()
	var r := await _http(id, "/models", null, 30.0)
	if not has(id): return false
	if r.code != 200 or not (r.json is Dictionary or r.json is Array):
		var hint: String = {401: "The key was not accepted", 403: "The key was refused for this service", 404: "No model list at this address"}.get(r.code, r.text if r.text != "" else "Unexpected answer (%d)" % r.code)
		state[id] = {"status": "error", "text": hint}; changed.emit(); return false
	var raw: Array = r.json if r.json is Array else r.json.get("data", r.json.get("models", [])); var out := []; var no := _rx(cat.skip)
	for m in raw:
		if not m is Dictionary: continue
		var name := str(m.get("id", m.get("name", ""))).trim_prefix("models/")
		if name == "" or no.search(name.to_lower()) or m.get("active", true) == false: continue
		var arch = m.get("architecture", {}); var ins = arch.get("input_modalities", []) if arch is Dictionary else []; var outs = arch.get("output_modalities", ["text"]) if arch is Dictionary else ["text"]
		var caps = m.get("capabilities", {}); if caps is Dictionary and caps.get("completion_chat", true) == false: continue
		if outs is Array and outs != ["text"]: continue
		var c = m.get("context_length", m.get("context_window", m.get("max_context_length", 0)))
		out.append({"id": name, "audio": ("audio" in ins) if ins is Array and not ins.is_empty() else (id == "gemini" and "gemini" in name), "free": _free(id, name, m), "vision": ("image" in ins) if ins is Array and not ins.is_empty() else _rx(cat.vision).search(name.to_lower()) != null, "ctx": int(c) if c is float or c is int else 0})
	models[id] = out; _rev += 1; var n := choices(id).size()
	# Some services publish their model list to anyone, so a list alone does not prove the key. The key is proven by a first tiny reply.
	state[id] = {"status": "ready", "text": "%d models, %d available to you" % [out.size(), n]}
	if n == 0: state[id].text += ("." if info[id].free == "yes" else ". Paid use is off")
	changed.emit(); return true

func test(id: String) -> bool:
	## A real round trip: list the models, then ask for one word.
	if not await connect_provider(id): return false
	var c := _rank(id, "fast", false)
	if c.is_empty(): notice.emit("%s is connected, but it has no free model to test with." % info[id].name if not paid_ok(id) else "No usable model found.", true); return true
	for m in c.slice(0, 3):
		var r := await _ask(id, m, [{"role": "user", "content": "Reply with the single word: ready"}], true, 40.0)
		if r.ok: state[id].status = "ready"; state[id].text = "Working. %d models available to you" % choices(id).size(); changed.emit(); return true
		if r.code in [401, 403]: state[id] = {"status": "error", "text": "The key was not accepted"}; changed.emit(); return false
		if r.code == 429: state[id].text = "Key accepted, but the limit is used up for now"; changed.emit(); return true
		state[id].text = r.text
	state[id].status = "error"; changed.emit(); return false

func _rx(p: String) -> RegEx: var r := RegEx.new(); r.compile(p); return r
func _free(id: String, name: String, m: Dictionary) -> bool:
	if info[id].free != "yes": return false
	if info[id].get("free_rule", "") != "zero_price": return true
	var pr = m.get("pricing", null)
	if not (pr is Dictionary) or not name.ends_with(":free"): return false
	for k in pr: if str(pr[k]).to_float() != 0.0: return false
	return pr.has("prompt") and pr.has("completion")

func allowed(id: String, m: Dictionary) -> bool: return m.free or paid_ok(id)
func choices(id: String) -> Array: return models[id].filter(func(m): return allowed(id, m) and not dead.has(id + "|" + m.id))

func score(name: String, skill: String) -> float:
	## How well a model's kind fits a kind of work, judged by its name.
	var k := skill + "|" + name
	if not _scores.has(k): _scores[k] = _score(name, skill)
	return _scores[k]
func _score(name: String, skill: String) -> float:
	var n := name.to_lower(); var s := 0.0
	for p in cat.skills.get(skill, {}): if _rx(p).search(n): s += cat.skills[skill][p]
	var b := _rx("(\\d+(?:\\.\\d+)?)b(?![a-z0-9])").search(n)
	if b: s += clampf(log(maxf(b.get_string(1).to_float(), 1.0)) * (5.0 if skill != "fast" else -2.0), -12.0, 32.0)
	elif skill != "fast": s += 16.0                    # size not stated: treat it as a medium model
	if n.begins_with("~"): s -= 6.0                    # an alias for another model in the list
	if "preview" in n or "exp" in n: s -= 4.0
	return s

func _rank(id: String, skill: String, vision: bool) -> Array:
	var c := choices(id).filter(func(m): return m.vision or not vision); var big := c.filter(func(m): var b := _rx("(\\d+(?:\\.\\d+)?)b(?![a-z0-9])").search(m.id.to_lower()); return b == null or b.get_string(1).to_float() >= 4.0); if not big.is_empty(): c = big      # very small models write poorly and are the last resort
	c.sort_custom(func(a, b): var x := score(a.id, skill); var y := score(b.id, skill); return x > y if x != y else a.id < b.id); return c.map(func(m): return m.id)

func pace(id: String, model: String, quick: bool) -> float:
	## Seconds for one answer: measured on this PC, or a guess for a model that has not been used yet.
	var m = cfg.speed.get(id + "|" + model + ("|quick" if quick else "")); return float(m.s) if m is Dictionary else float(info[id].get("pace", 6.0)) * (1.0 if quick else 2.5)
func worth(id: String, model: String, skill: String) -> float:
	## Fit for the work, minus the time it takes, minus recent trouble. For quick work the time decides.
	var quick := skill == "fast"; var p := pace(id, model, quick); return score(model, skill) - (minf(p, 40.0) * 3.0 if quick else minf(p, 150.0) * 0.22) - 14.0 * minf(bad.get(id + "|" + model, 0), 4.0)
func skill_of(slot: String) -> String: return cat.agents.get(slot, "fast")

const TURN := ["command", "desktop", "engineering", "oversight", "research", "automation", "knowledge", "evolution", "creative", "resources", "recovery"]      # who chooses first
func plan_for(slot: String, vision := false) -> Array:
	## Ordered [provider, model] pairs for one agent. First the owner's own choice, then the model that suits this agent best. Agents spread over
	## models and services, so that one free limit is not used up by everybody. What follows is the way out when a limit is reached: other services first.
	var ids := ready_ids(); var k := "%d %s" % [_rev, ids]
	if _plans.get("key", "") != k: _plans = {"key": k}
	var me := "%s %s" % [slot, vision]
	if _plans.has(me): return _plans[me].duplicate()
	var moved: bool = cfg.order != Array(cat.providers.map(func(p): return p.id)); var all := {}                    # the owner has put the services into an order of their own
	for skill in ["reason", "code", "write", "fast"]:
		var l := []
		for i in ids.size(): for m in _rank(ids[i], skill, false).slice(0, 12): l.append([worth(ids[i], m, skill) - i * (9.0 if moved else 0.5), ids[i], m])
		all[skill] = l
	if not _plans.has("first"):
		var first := {}; var uses := {}; var load_ := {}
		for s in TURN + cat.agents.keys().filter(func(x): return x not in TURN):
			var best := []; var top := -1e9; var pin_ := _pinned(s, false)
			if not pin_.is_empty(): best = pin_
			else: for c in all[skill_of(s)]:
				var v: float = c[0] - 9.0 * uses.get(c[1] + "|" + c[2], 0) - 2.5 * load_.get(c[1], 0)
				if v > top: top = v; best = [c[1], c[2]]
			if not best.is_empty(): first[s] = best; uses[best[0] + "|" + best[1]] = uses.get(best[0] + "|" + best[1], 0) + 1; load_[best[0]] = load_.get(best[0], 0) + 1
		_plans["first"] = first
	var out := []; var p := _pinned(slot, vision); var skill := skill_of(slot); var left := []; var had := {}
	if not p.is_empty(): out.append(p)
	elif not vision and _plans.first.has(slot): out.append(_plans.first[slot])
	if vision: for i in ids.size(): for m in _rank(ids[i], skill, true).slice(0, 4): left.append([worth(ids[i], m, skill) - i * (9.0 if moved else 0.5), ids[i], m])
	else: left = all[skill].duplicate()
	for c in out: had[c[0]] = 1
	while out.size() < 16 and not left.is_empty():
		var top := -1e9; var at := 0
		for i in left.size(): var v: float = left[i][0] - 12.0 * had.get(left[i][1], 0); if v > top: top = v; at = i
		var c: Array = left[at]; left.remove_at(at)
		if [c[1], c[2]] in out: continue
		had[c[1]] = had.get(c[1], 0) + 1; out.append([c[1], c[2]])
	_plans[me] = out; return out.duplicate()
func _pinned(slot: String, vision: bool) -> Array:
	var c: String = cfg.agents.get(slot, "")
	if "|" not in c: return []
	var p := c.split("|", true, 1); return [p[0], p[1]] if info.has(p[0]) and usable(p[0]) and choices(p[0]).any(func(m): return m.id == p[1] and (m.vision or not vision)) else []

func _timed(id: String, model: String, quick: bool, secs: float) -> void:
	## Remembers how long a model takes. The plan is made again when that changes noticeably.
	var k := id + "|" + model + ("|quick" if quick else ""); var old := pace(id, model, quick); var m = cfg.speed.get(k); var s: float = secs if not m is Dictionary else lerpf(float(m.s), secs, 0.4)
	if not m is Dictionary and cfg.speed.size() > 240: cfg.speed.erase(cfg.speed.keys()[0])
	cfg.speed[k] = {"s": snappedf(s, 0.1), "n": (int(m.n) if m is Dictionary else 0) + 1}; _dirty = true
	if absf(s - old) > maxf(1.5, old * 0.35): _rev += 1

# --- asking ---------------------------------------------------------------------------------------------------------------------------
func _ask(id: String, model: String, msgs: Array, quick := false, secs := TIMEOUT, gone := Callable()) -> Dictionary:
	var body := {"model": model, "messages": msgs}; var mx: Array = info[id].get("max", []); var both := id + "|" + model; var r := {}; var began := now()
	if not mx.is_empty(): body[mx[0]] = int(mx[1])
	while true:
		# Many free models think for half a minute before a one-line answer. For quick work they are told not to. Each service has its own word for that, and not every model accepts it.
		var ways: Array = info[id].get("calm", []) if quick else []; var way := int(cfg.calm.get(both, 0)); var b := body.duplicate()
		if way < ways.size(): b.merge(ways[way])
		marks.get_or_add(id, []).append(now()); _use(id, 1, 0, 0); began = now(); r = await _http(id, "/chat/completions", b, secs, "", gone); _limits(id, r.get("head", {}))
		if r.code in [400, 422] and way < ways.size() and _rx("reason|think|effort|template|extra|param|field|argument|unknown|support").search(str(r.text).to_lower()) != null: cfg.calm[both] = way + 1; _dirty = true; continue
		break
	var out := {"ok": false, "code": r.code, "text": r.text, "provider": id, "model": model, "wait": 0.0}
	if r.code == 200 and r.json is Dictionary:
		var ch = r.json.get("choices", []); var msg = ch[0].get("message", {}) if ch is Array and not ch.is_empty() and ch[0] is Dictionary else {}
		var t = msg.get("content", "") if msg is Dictionary else ""
		if t is Array: t = "".join(t.map(func(x): return str(x.get("text", "")) if x is Dictionary else ""))
		t = _rx("(?s)<think>.*?(</think>|$)").sub(str(t) if t != null else "", "", true)
		var u = r.json.get("usage", {}); if u is Dictionary: _use(id, 0, int(u.get("prompt_tokens", 0)), int(u.get("completion_tokens", 0)))
		if t.strip_edges() != "": out.ok = true; out.text = t; _timed(id, model, quick, now() - began); out["cut"] = ch[0].get("finish_reason", "") == "length"
		else: out.code = 0; out.text = str(r.json.error.get("message", "Error")) if r.json.get("error") is Dictionary else "The model sent an empty reply"
	elif r.code == 429: out.wait = _retry(r); out["whole"] = _whole(str(r.get("raw", "")).to_lower())
	elif r.code == 0 and str(r.text) == "No answer in time": _timed(id, model, quick, secs * 1.5)
	return out
static func _whole(raw: String) -> bool:
	## True when the limit belongs to the account or the service, so that its other models are used up too.
	return RegEx.create_from_string("free-models-per|per-day-high-balance|account|all models|anonymous|ip address").search(raw) != null and not "upstream" in raw

func _use(id: String, n: int, i: int, o: int) -> void:
	var d := today()
	if not cfg.days.has(d):
		cfg.days[d] = {}; var ks: Array = cfg.days.keys(); ks.sort()
		while ks.size() > 31: cfg.days.erase(ks.pop_front())
	var u: Dictionary = cfg.days[d].get(id, {"calls": 0, "in": 0, "out": 0}); u.calls += n; u["in"] += i; u.out += o; cfg.days[d][id] = u; _dirty = true
func used(id: String) -> Dictionary: return cfg.days.get(today(), {}).get(id, {"calls": 0, "in": 0, "out": 0})

static func seconds(s: String) -> float:
	## "7.66s", "2m59.56s", "1h2m", "120ms", "30"
	if s.is_valid_float(): return s.to_float()
	var t := 0.0; var r := RegEx.new(); r.compile("(\\d+(?:\\.\\d+)?)(ms|h|m|s)")
	for m in r.search_all(s): t += m.get_string(1).to_float() * {"ms": 0.001, "s": 1.0, "m": 60.0, "h": 3600.0}[m.get_string(2)]
	return t

func _limits(id: String, h: Dictionary) -> void:
	for kind in ["requests", "tokens"]:
		var l = h.get("x-ratelimit-remaining-" + kind); var m = h.get("x-ratelimit-limit-" + kind, h.get("x-ratelimit-" + kind))
		if l != null and str(l).is_valid_float(): state[id]["left_" + kind] = str(l).to_float()
		if m != null and str(m).is_valid_float(): state[id]["limit_" + kind] = str(m).to_float()

func _retry(r: Dictionary) -> float:
	var h: Dictionary = r.head; var w := 0.0
	if h.has("retry-after"): w = seconds(h["retry-after"])
	if w <= 0.0 and h.has("x-ratelimit-reset"): var at: float = h["x-ratelimit-reset"].to_float(); w = (at / 1000.0 if at > 1e11 else at) - now() if at > 1e9 else at
	if w <= 0.0: var t := str(r.text).to_lower(); w = 3600.0 if "per day" in t or "daily" in t or "per-day" in t else 45.0
	if RegEx.create_from_string("(?i)per ?-?_?day|daily").search(str(r.get("raw", "")) + str(r.text)): w = maxf(w, 1800.0)          # a daily allowance does not come back in the half minute some services name
	return clampf(w, 1.0, 86400.0)

func resting(id: String, model: String) -> float: return maxf(cool.get(id, 0.0), cool.get(id + "|" + model, 0.0)) - now()

func _room(id: String) -> float:
	## Seconds until this service may be asked again without going over its requests per minute. Short bursts are fine, more than allowed is not.
	var m: Array = marks.get_or_add(id, []); var t := now()
	while not m.is_empty() and m[0] < t - 60.0: m.pop_front()
	var rpm := int(info[id].get("rpm", 20)); return 0.0 if m.size() < rpm else maxf(0.0, m[m.size() - rpm] + 60.2 - t)

func call_agent(slot: String, msgs: Array, vision := false, patience := 900.0, waiting := Callable(), alive := Callable(), quick := false) -> Dictionary:
	## Works through the agent's plan. The whole conversation is sent each time, so changing model keeps the context, and the change happens without a word:
	## which services rest stands in Settings. When everything is resting it waits for the first limit to reset instead of trying to get round it.
	## `alive` false = this one agent was stopped. `quick` = an answer at once matters more than long thinking.
	var began := now(); var mine := stop_id; var why := "No provider is connected"; var tries := 0; var skip := {}   # refused for this request only: the next request may be fine
	quick = quick or skill_of(slot) == "fast"; var gone := func() -> bool: return mine != stop_id or (alive.is_valid() and not alive.call())
	var stopped := {"ok": false, "stopped": true, "text": "Stopped"}
	while tries < 18:
		var plan := plan_for(slot, vision).filter(func(c): return not skip.has(c[0] + "|" + c[1]))
		if plan.is_empty() and not skip.is_empty(): return {"ok": false, "text": why}
		if plan.is_empty(): return {"ok": false, "text": "No free model that can read images is connected" if vision and online() else why}
		var pick := []; var soon := 1e12
		for c in plan:
			var w := maxf(resting(c[0], c[1]), _room(c[0]))
			if w <= 0.0: pick = c; break
			soon = minf(soon, w)
		if pick.is_empty():
			if now() + soon - began > patience: return {"ok": false, "queued": true, "text": "Every free option is resting. The first is available again in %s." % span(soon)}
			if waiting.is_valid() and soon > 2.0: waiting.call(soon)
			if not await _sleep(soon + 0.3, mine, gone): return stopped
			continue
		var id: String = pick[0]; var both: String = id + "|" + pick[1]; var secs := TIMEOUT if not quick else (14.0 if tries < 3 and plan.size() > 1 else 45.0)
		tries += 1; state[id].status = "busy"; changed.emit(); var r := await _ask(id, pick[1], msgs, quick, secs, gone)
		if state[id].status == "busy": state[id].status = "ready"
		if gone.call(): changed.emit(); return stopped
		if r.ok: if bad.erase(both): _rev += 1
		if r.ok: changed.emit(); return r
		why = "%s: %s" % [info[id].name, r.text]
		match r.code:
			401: state[id] = {"status": "error", "text": "The key was not accepted"}; notice.emit("%s no longer accepts the key." % info[id].name, true)
			402: cool[id] = now() + 86400.0; state[id].text = "Out of credit. Nothing was charged by this app"
			404: dead[both] = r.text; _rev += 1
			403, 400, 413, 422: skip[both] = true
			429:
				var n: int = bad.get(both, 0); var rest: float = minf(r.wait * pow(2.0, n), maxf(r.wait, 3600.0)); cool[id if r.get("whole", false) else both] = now() + rest; bad[both] = n + 1; _rev += 1; state[id].text = "Limit reached, back in %s" % span(rest)
			_: bad[both] = bad.get(both, 0) + 1; cool[both] = now() + 20.0 * bad[both]; _rev += 1
		changed.emit()
	return {"ok": false, "text": why}

func ears() -> Array:
	## Ways to turn speech into text, best first: [provider, model, "stt" or "chat"].
	var out := []
	for id in ready_ids():
		var t = info[id].get("stt", "")
		if t != "" and keys.has(id) and (info[id].free == "yes" or paid_ok(id)): out.append([id, t, "stt"])
	for id in ready_ids(): for m in choices(id): if m.get("audio", false): out.append([id, m.id, "chat"]); break
	return out

func hear(wav: PackedByteArray, hint: String) -> Dictionary:
	var why := "No connected service can understand speech"
	for e in ears():
		if resting(e[0], e[1]) > 0.0: continue
		var id: String = e[0]; var r: Dictionary
		if e[2] == "stt":
			var b := "akatsuki%d" % randi(); var body := PackedByteArray()
			for f in [["model", e[1]], ["response_format", "json"], ["prompt", hint.left(600)]]: body.append_array(("--%s\r\nContent-Disposition: form-data; name=\"%s\"\r\n\r\n%s\r\n" % [b, f[0], f[1]]).to_utf8_buffer())
			body.append_array(("--%s\r\nContent-Disposition: form-data; name=\"file\"; filename=\"speech.wav\"\r\nContent-Type: audio/wav\r\n\r\n" % b).to_utf8_buffer()); body.append_array(wav); body.append_array(("\r\n--%s--\r\n" % b).to_utf8_buffer())
			marks.get_or_add(id, []).append(now()); _use(id, 1, 0, 0); r = await _http(id, "/audio/transcriptions", body, 40.0, b); _limits(id, r.get("head", {}))
			if r.code == 200 and r.json is Dictionary and str(r.json.get("text", "")).strip_edges() != "": return {"ok": true, "text": str(r.json.text).strip_edges(), "via": info[id].name}
		else:
			r = await _ask(id, e[1], [{"role": "user", "content": [{"type": "text", "text": "Transcribe the speech word for word. It may be English, Hindi or Hinglish. Write Hindi in Latin letters. Names that may be said: %s. Write only the transcript." % hint}, {"type": "input_audio", "input_audio": {"data": Marshalls.raw_to_base64(wav), "format": "wav"}}]}], true, 40.0)
			if r.ok: var t: String = r.text.strip_edges().trim_prefix("\"").trim_suffix("\""); if t != "" and "transcri" not in t.to_lower() and t.length() < 1200: return {"ok": true, "text": t, "via": info[id].name}
		if r.code == 429: cool[id + "|" + e[1]] = now() + _retry(r) if r.has("head") else now() + maxf(r.get("wait", 60.0), 20.0)
		why = "%s: %s" % [info[id].name, r.text]
	return {"ok": false, "text": why}

func _sleep(s: float, mine: int, gone := Callable()) -> bool:
	var until := now() + s
	while now() < until:
		if mine != stop_id or (gone.is_valid() and gone.call()): return false
		await get_tree().process_frame
	return mine == stop_id

static func span(s: float) -> String: return "%d s" % ceili(s) if s < 90.0 else ("%d min" % ceili(s / 60.0) if s < 5400.0 else "%.1f h" % (s / 3600.0))

var _t := 0.0
func _process(d: float) -> void:
	_t += d; _next_bg()
	if _dirty and _t > 5.0: _t = 0.0; _dirty = false; _write()
