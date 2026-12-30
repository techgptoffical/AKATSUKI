class_name Flows
extends Node
## Saved workflows: real orders that run on a schedule while the app is open. Each one is approved by the owner when it is saved.
signal due(f: Dictionary)
const DAYS := ["sunday", "monday", "tuesday", "wednesday", "thursday", "friday", "saturday"]
var file := "user://workflows.json"
var list: Array = []
var _t := 0.0
func _ready() -> void:
	var d = JSON.parse_string(FileAccess.get_file_as_string(file)) if FileAccess.file_exists(file) else []
	if d is Array: list = d.filter(func(x): return x is Dictionary and x.has_all(["name", "agent", "order", "when", "next", "on"]))
	for f in list: if f.next < Time.get_unix_time_from_system(): f.next = after(parse(f.when), local())          # missed while closed: wait for the next time instead of firing at once
func save() -> void: var f := FileAccess.open(file, FileAccess.WRITE); if f: f.store_string(JSON.stringify(list, "\t"))
static func local() -> float: return Time.get_unix_time_from_system() + Time.get_time_zone_from_system().bias * 60.0

static func parse(s: String) -> Dictionary:
	s = s.to_lower().strip_edges(); var r := RegEx.new()
	if s == "hourly" or s == "every hour": return {"every": 3600.0}
	r.compile("every (\\d+) ?(min|hour)"); var m := r.search(s)
	if m: var n := maxi(m.get_string(1).to_int(), 1); return {"every": maxf(n * (60.0 if m.get_string(2) == "min" else 3600.0), 300.0)}
	r.compile("(\\d{1,2})(?::(\\d\\d))? ?(am|pm)?"); m = r.search(s)
	if m == null: return {}
	var h := m.get_string(1).to_int(); if m.get_string(3) == "pm" and h < 12: h += 12
	if m.get_string(3) == "am" and h == 12: h = 0
	if h > 23 or m.get_string(2).to_int() > 59: return {}
	var o := {"at": h * 3600.0 + m.get_string(2).to_int() * 60.0, "day": -1}
	for i in 7: if DAYS[i] in s: o.day = i
	return o if o.day >= 0 or "dai" in s or "every day" in s or "roz" in s else {}
static func after(p: Dictionary, now: float) -> float:
	## Returns the next time in real unix seconds. `now` is local time.
	var bias: float = Time.get_time_zone_from_system().bias * 60.0
	if p.is_empty(): return 1e15
	if p.has("every"): return now + p.every - bias
	var t: float = floorf(now / 86400.0) * 86400.0 + p.at
	while t <= now or (p.day >= 0 and int(Time.get_datetime_dict_from_unix_time(int(t)).weekday) != p.day): t += 86400.0
	return t - bias
func add(name_: String, agent: String, order: String, when: String) -> void: remove(name_); list.append({"name": name_.left(60), "agent": agent, "order": order, "when": when, "next": after(parse(when), local()), "on": true, "last": ""}); save()
func remove(name_: String) -> bool: var n := list.size(); list = list.filter(func(f): return f.name.to_lower() != name_.to_lower()); save(); return list.size() < n
func describe() -> String: return "\n".join(list.map(func(f): return "%s: %s, %s, %s. Last run: %s" % [f.name, f.when, f.agent, f.order, f.last if f.last != "" else "never"])) if not list.is_empty() else "No workflows are saved"
func _process(d: float) -> void:
	_t += d
	if _t < 5.0: return
	_t = 0.0; var now := Time.get_unix_time_from_system()
	for f in list: if f.on and f.next <= now: f.next = after(parse(f.when), local()); f.last = Time.get_datetime_string_from_system(false, true); save(); due.emit(f)
