class_name Sound
extends Node
## Quiet by default. A few short, soft sounds mark moments that matter; nothing loops unless the owner turns it on, and rain is only
## ever heard while it is really raining outside the house. All sounds are original, made by tools/sound/make.py.
const DIR := "res://assets/sound/"
var world: PixelWorld
var mute := false
var level := {"ambient": 0.0, "weather": 0.0, "interface": 0.5, "voice": 0.8}      # 0..1 each, changed in Settings
var loops := {}
var pool: Array[AudioStreamPlayer] = []
var _since := {}

func setup(w: PixelWorld, s: Simulation) -> void:
	world = w
	for i in 4: var p := AudioStreamPlayer.new(); add_child(p); pool.append(p)
	s.bus.event.connect(_heard)

func _heard(e: Dictionary) -> void:
	var c := {"MissionAssigned": "start", "WaitingForApproval": "ask", "MissionCompleted": "done", "MissionFailed": "ask"}
	if c.has(e.type): play(c[e.type])

func play(n: String) -> void:
	## start = an agent is called, listen / heard = voice on and off, ask = needs you, done = mission complete. The same sound never repeats within a second.
	var now := Time.get_ticks_msec()
	if mute or level.interface <= 0.0 or now - int(_since.get(n, -9999)) < 1000: return
	_since[n] = now
	for p in pool: if not p.playing: p.stream = load(DIR + n + ".wav"); p.volume_db = linear_to_db(level.interface * 0.6); p.play(); return

func _loop(n: String, goal: float, d: float) -> void:
	if goal <= 0.0 and not loops.has(n): return
	if not loops.has(n): var p := AudioStreamPlayer.new(); var st: AudioStreamWAV = load(DIR + n + ".wav").duplicate(); st.loop_mode = AudioStreamWAV.LOOP_FORWARD; st.loop_end = int(st.get_length() * st.mix_rate); p.stream = st; p.volume_db = -80.0; add_child(p); loops[n] = p
	var q: AudioStreamPlayer = loops[n]; var v := move_toward(db_to_linear(q.volume_db), goal, d * 0.4); q.volume_db = linear_to_db(maxf(v, 0.0001))
	if v > 0.001 and not q.playing: q.play()
	elif v <= 0.001: q.queue_free(); loops.erase(n)

func _process(d: float) -> void:
	if world == null or world.rig.house == null: return
	var on := 0.0 if mute or not world.visible else 1.0; var outside: bool = world.rig.room_id == "garden"; var night: float = 1.0 - world.sky.day
	_loop("rain", on * level.weather * world.sky.wet * (0.5 if outside else 0.28), d); _loop("room", on * level.ambient * 0.25, d); _loop("night", on * level.ambient * night * (1.0 - world.sky.wet) * (0.5 if outside else 0.0), d)
