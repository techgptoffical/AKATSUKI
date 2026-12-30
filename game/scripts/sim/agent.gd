class_name Agent
extends Node3D
## One resident: needs, navigation, slot use and a local utility brain. Missions always outrank everyday life.
signal state_changed(a: Agent)
const LEISURE := {   # slot kind: [label, min s, max s, need served, likes key]
	"dine": ["Eating", 22, 40, "food", ""], "pantry": ["Fetching token food", 5, 8, "food", ""], "cook": ["Cooking", 14, 26, "food", "social"], "fridge": ["Getting a drink", 7, 12, "drink", ""],
	"lounge": ["Relaxing", 25, 55, "fun", "tv"], "read": ["Reading", 30, 60, "fun", "read"], "browse": ["Choosing a book", 8, 14, "fun", "read"], "arcade": ["Playing arcade", 20, 45, "fun", "game"],
	"console": ["Playing console", 30, 60, "fun", "game"], "chess": ["Playing chess", 40, 70, "social", "game"], "pingpong": ["Playing table tennis", 28, 50, "social", "game"], "bench": ["Sitting outside", 25, 50, "fun", "garden"],
	"swing": ["On the swing", 20, 40, "fun", "swing"], "pond": ["Watching the pond", 14, 30, "fun", "garden"], "wash": ["Washing hands", 7, 12, "clean", ""], "private": ["In the bathroom", 10, 16, "clean", ""],
	"shower": ["In the bath", 22, 40, "clean", ""], "bed": ["Sleeping", 70, 130, "energy", ""], "work": ["Personal project", 26, 50, "work", ""], "work_stand": ["Tinkering", 18, 34, "work", ""], "inspect": ["Checking systems", 10, 20, "work", ""],
	"coffee": ["Making coffee", 12, 22, "drink", ""], "snack": ["Having a snack", 14, 24, "food", ""], "window": ["Looking out over the city", 16, 32, "fun", "garden"], "chat": ["Talking shop", 26, 48, "social", "social"],
	"bonsai": ["Tending the bonsai", 14, 28, "fun", "garden"], "cat": ["Keeping the cat company", 12, 24, "social", "garden"]}
const PAIRED := ["chess", "pingpong", "chat"]
var info: Dictionary
var slot_name: String
var sim: Node
var house: House
var anim := Pose.new()
var needs := {"drink": 0.7, "food": 0.8, "energy": 0.8, "fun": 0.6, "social": 0.6, "clean": 0.8, "work": 0.6}
var state := "Idle"
var label := "Settling in"
var mode := "free"               # free | mission
var place := {}                  # the slot being used or walked to
var seated := false
var timer := 0.0
var path := PackedVector3Array()
var pi_ := 1
var blend := 0.0                 # 0 at the approach point, 1 in the slot
var history: Array[String] = []
var partner: Agent
var yaw := 0.0
var on_arrive := {}              # act override, label, state, seconds
var rng := RandomNumberGenerator.new()
var stuck := 0.0
var duty := {}                  # what the real work asks of this agent now, see duty.gd; empty = genuinely free
var outcome := ""               # done or failed: how the last piece of real work ended
var ack := 0.0                  # seconds left of taking the order, before walking off
var activation := 0.0           # seconds left of the ability sequence before mission work starts

func setup(i: Dictionary, s: Node, h: House) -> void:
	info = i; slot_name = i.slot; sim = s; house = h; name = i.slot
	rng.seed = hash(i.slot) ^ s.seed_value
	for k in needs: needs[k] = rng.randf_range(0.35, 0.95)

func owner_of(s: Dictionary) -> String: return s.get("owner", house.rooms[s.room].agent)

func busy_in_mission() -> bool: return mode == "mission"

func at_work() -> bool: return seated and blend >= 1.0 and place.get("room", "") != "" and owner_of(place) == slot_name

func release() -> void:
	if not place.is_empty() and place.taken == slot_name: place.taken = ""
	place = {}
	if partner:
		var p := partner
		partner = null
		if p.partner == self: p.partner = null; p.timer = minf(p.timer, rng.randf_range(1.0, 4.0))

func go(s: Dictionary, arrive: Dictionary) -> bool:
	if not s.is_empty() and s.taken not in ["", slot_name]: return false
	var from := global_position
	if seated and not place.is_empty(): from = place.approach
	var p := house.find_path(from, s.approach)
	if p.size() < 1: return false
	var leaving := place.duplicate() if seated else {}
	release()
	place = s; s.taken = slot_name; on_arrive = arrive
	path = p; pi_ = 1 if p.size() > 1 else 0
	if not leaving.is_empty(): _exit = leaving
	seated = false; stuck = 0.0; activation = 0.0; ack = 0.9 if arrive.get("ack", false) else 0.0
	label = arrive.label; _state(arrive.get("travel_state", "Walking") if ack <= 0.0 else ("Waking up" if leaving.get("kind", "") == "bed" else "Acknowledging"))
	return true

var _exit := {}

func _state(s: String) -> void:
	if state != s: state = s
	state_changed.emit(self)

func step(dt: float) -> void:
	for k in ["drink", "food", "energy", "fun", "social", "clean", "work"]:
		needs[k] = maxf(0.0, needs[k] - dt * {"drink": 0.0021, "food": 0.0016, "energy": 0.0011, "fun": 0.0020, "social": 0.0017, "clean": 0.0013, "work": 0.0019}[k])
	var sp := 0.0
	if not _exit.is_empty():                       # stand up and step clear before walking
		blend = maxf(0.0, blend - dt * (0.75 if _exit.kind == "bed" else 1.9))
		_settle(_exit)
		anim.action = "idle"
		if blend <= 0.0: _exit = {}
	elif ack > 0.0:
		ack -= dt; yaw = lerp_angle(yaw, 0.0, 0.2); rotation.y = yaw; anim.action = "idle"
		if state != "Acknowledging": _state("Acknowledging")
		if ack <= 0.0: _state(on_arrive.get("travel_state", "Walking"))
	elif not place.is_empty() and not seated:
		if pi_ < path.size(): sp = _follow(dt)
		else:
			seated = true; blend = 0.0
			timer = on_arrive.get("seconds", 20.0)
			label = on_arrive.label
			activation = 3.0 if on_arrive.get("activate", false) else 0.0
			_state("Activating ability" if activation > 0.0 else on_arrive.get("state", "Relaxing"))
	elif seated and activation > 0.0:
		activation -= dt
		yaw = lerp_angle(yaw, 0.0, 0.12); rotation.y = yaw
		anim.action = "activate"
		if activation <= 0.0: _state(on_arrive.get("state", "Working"))
	elif seated:
		blend = minf(1.0, blend + dt * 1.7)
		_settle(place)
		anim.seat_height = place.seat
		anim.action = on_arrive.get("act", place.act) if blend > 0.25 else "idle"
		if place.kind in LEISURE and mode == "free":
			var nd: String = LEISURE[place.kind][3]
			needs[nd] = minf(1.0, needs[nd] + dt * (0.012 if place.kind == "bed" else 0.022))
		if partner: needs.social = minf(1.0, needs.social + dt * 0.02)
		timer -= dt
		if timer <= 0.0 and mode == "free": think()
	else:
		timer -= dt
		if timer <= 0.0 and mode == "free": think()
	anim.speed = sp
	anim.mood = {"Working": "focus", "Researching": "focus", "Gaming": "joy", "Completing": "joy", "Recovering": "worry", "Waiting for approval": "worry"}.get(state, "")

func leave_work(how: String) -> void:
	## The real work has ended: stand up, show how it went, then everyday life again.
	var up := place.duplicate() if seated else {}
	release(); mode = "free"; duty = {}; outcome = ""; ack = 0.0; activation = 0.0; path = PackedVector3Array(); pi_ = 0
	if not up.is_empty(): _exit = up
	seated = false; timer = 3.4 if how != "" else 1.0; label = {"done": "Finished the work", "failed": "The work was interrupted"}.get(how, "Free again"); _state({"done": "Completing", "failed": "Setback"}.get(how, "Idle"))

func _settle(s: Dictionary) -> void:
	var e := smoothstep(0.0, 1.0, blend)
	global_position = (s.approach as Vector3).lerp(s.pos, e)
	yaw = lerp_angle(yaw, s.yaw, 0.18 if blend < 1.0 else 1.0)
	rotation.y = yaw

func _follow(dt: float) -> float:
	var hurry := 1.75 if mode == "mission" else 1.0
	var v: float = 1.5 * info.style.stride * hurry
	var p := global_position
	var goal := path[pi_]
	var d := Vector3(goal.x - p.x, 0, goal.z - p.z)
	var len := d.length()
	if len < maxf(0.12, v * dt):
		global_position = Vector3(goal.x, goal.y - 0.17, goal.z); pi_ += 1
		return v
	var dir := d / len
	# Soft sidestep: agents lean around each other but never block, so corridors cannot deadlock.
	var push := Vector3.ZERO
	for o in sim.agents:
		if o == self or o.seated or o.house != house: continue
		var r: Vector3 = p - o.global_position
		if absf(r.y) < 1.0 and r.length_squared() < 0.72: push += Vector3(dir.z, 0, -dir.x) * (0.45 if r.dot(Vector3(dir.z, 0, -dir.x)) >= 0.0 else -0.45)
	var mv := (dir + push.limit_length(0.5)).normalized() * v * dt
	p += mv
	p.y = lerpf(p.y, goal.y - 0.17 if len < 0.6 else p.y + (goal.y - 0.17 - p.y) * (v * dt / len), 1.0 if len >= 0.6 else 0.3)
	global_position = p
	yaw = lerp_angle(yaw, atan2(dir.x, dir.z), 1.0 - exp(-dt * 9.0)); rotation.y = yaw
	stuck += dt
	if stuck > 90.0: sim.faults.append("%s stuck walking to %s/%s" % [slot_name, place.room, place.kind]); pi_ = path.size(); stuck = 0.0
	return v

func think() -> void:
	## Utility choice: urgent needs, personal taste, novelty and distance. No AI model involved.
	partner = null
	var best := {}
	var top := -1e9
	for s in house.slots:
		if s.taken != "" or s.kind not in LEISURE: continue
		var owner: String = owner_of(s)
		if owner != "" and owner != slot_name: continue
		if s.kind == "bed" and s != sim.bed_of(slot_name): continue
		var l: Array = LEISURE[s.kind]
		var u: float = pow(1.0 - needs[l[3]], 1.6) * 2.2
		if s.kind == "bed" and needs.energy > 0.35: continue
		if l[4] != "": u += info.likes.get(l[4], 0.3) * 0.9
		u -= 1.5 * float(history.count(s.kind)) + (1.2 if not history.is_empty() and history[-1] == s.kind else 0.0)
		u -= global_position.distance_to(s.approach) * 0.022
		u += rng.randf() * 0.7
		if s.kind in PAIRED and sim.find_partner(self, s).is_empty(): continue
		if u > top: top = u; best = s
	if best.is_empty(): timer = 3.0; label = "Pausing"; _state("Idle"); return
	if best.kind in PAIRED:
		var pr: Dictionary = sim.find_partner(self, best)
		var secs := 1.35 * rng.randf_range(LEISURE[best.kind][1], LEISURE[best.kind][2])
		if go(best, _arrive(best, secs)) and pr.agent.go(pr.slot, pr.agent._arrive(pr.slot, secs)):
			partner = pr.agent; pr.agent.partner = self
			pr.agent._remember(best.kind); _remember(best.kind)
		return
	if go(best, _arrive(best, 1.35 * rng.randf_range(LEISURE[best.kind][1], LEISURE[best.kind][2]))): _remember(best.kind)
	else: timer = 2.0

func _remember(k: String) -> void:
	history.append(k)
	if history.size() > 5: history.pop_front()
	sim.stats[slot_name][k] = sim.stats[slot_name].get(k, 0) + 1

func _arrive(s: Dictionary, secs: float) -> Dictionary:
	var st: String = {"dine": "Eating", "pantry": "Eating", "fridge": "Drinking", "cook": "Cooking", "bed": "Sleeping", "read": "Reading", "browse": "Reading", "wash": "Bathroom", "private": "Bathroom", "shower": "Bathroom", "coffee": "Drinking", "snack": "Eating", "chat": "Talking", "arcade": "Gaming", "console": "Gaming",
		"chess": "Gaming", "pingpong": "Gaming", "work": "Working", "work_stand": "Working", "inspect": "Working"}.get(s.kind, "Relaxing")
	var act: String = s.act
	if s.kind == "wash" and rng.randf() < 0.4: act = "brush"
	if s.kind == "lounge": act = ["sit", "sit_talk", "sit_read"][rng.randi() % 3]
	return {"label": "Brushing teeth" if act == "brush" else LEISURE[s.kind][0], "state": st, "act": act, "seconds": secs}
