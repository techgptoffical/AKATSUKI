class_name PixelResident
extends Node2D
## Draws one agent from a supplied sprite sheet: <slot>.png + .json in the optional characters folder beside the app. With no sheet a small light is drawn instead.
const SHADER := "shader_type canvas_item; uniform vec3 light = vec3(1.0); uniform float glow = 0.0; varying float lx; void vertex() { lx = VERTEX.x; } void fragment() { vec4 c = COLOR; c.rgb *= light; float g = floor(clamp(lx / 34.0 + 0.25, 0.0, 1.0) * 4.0) / 4.0; c.rgb += c.rgb * vec3(0.25, 0.62, 0.95) * glow * g; COLOR = c; }"
const SEAT := {"lounge": 16, "read": 14, "console": 4, "bench": 8, "bed": 6}     # how far forward of the spot a body sits, so it is on the furniture and not behind it
var agent: Agent
var low := 0                      # pixels hidden below the bath's water line
var sheet: Texture2D
var base: Texture2D
var bath: Texture2D             # second outfit, worn only in the bath: <slot>_bath.png with the same layout
var info: Dictionary
var light_map: Image
var day_map: Image
var sky: DaySky
static var props := {}
const TOOLS := ["knowledge", "research", "automation", "creative", "recovery", "resources", "evolution", "oversight"]      # what lies in the hands at the own desk; engineering and desktop use the laptop
const SIGN := {"approve": ["..###..", ".#...#.", ".....#.", "...##..", "...#...", ".......", "...#..."], "queue": ["#######", ".#...#.", "..###..", "...#...", "..#.#..", ".#.#.#.", "#######"], "stand": [".......", ".......", ".......", "#..#..#", ".......", ".......", "......."], "ack": ["...#...", "...#...", "...#...", "...#...", "...#...", ".......", "...#..."]}
var anim := ""
var t := 0.0
var frame := 0
var flip := false
var face := "front"
var last := Vector2.ZERO
var busy := 0.0
static var _shader: Shader         # one for everybody: eleven equal ones built at the same moment on the first start could crash the engine
var mat := ShaderMaterial.new()

func setup(a: Agent, dir: String, lm: Image) -> void:
	agent = a; busy = float(hash(a.slot_name) % 24); light_map = lm; last = House.to_px(a.global_position)
	base = _sheet(dir); sheet = base
	if sheet == null: return
	bath = _sheet(dir + "_bath")
	if props.is_empty(): for n in ["laptop", "popcorn", "bento", "pieces", "noodles"] + TOOLS: props[n] = load("res://assets/pixel/prop_%s.png" % n)
	if _shader == null: _shader = Shader.new(); _shader.code = SHADER
	mat.shader = _shader; material = mat

func _sheet(path: String) -> Texture2D:
	## Files here come from outside the app, so they are checked before use and a bad one is skipped.
	if not FileAccess.file_exists(path + ".png") or not FileAccess.file_exists(path + ".json"): return null
	var d = JSON.parse_string(FileAccess.get_file_as_string(path + ".json")); var im := Image.load_from_file(path + ".png")
	if im == null or im.is_empty() or im.get_width() > 8192 or im.get_height() > 16384 or not d is Dictionary or not d.get("anims") is Dictionary or d.anims.is_empty(): push_warning("Skipped character file " + path.get_file()); return null
	for k in ["w", "h", "ox", "oy"]: if not d.get(k) is float: push_warning("Skipped character file " + path.get_file()); return null
	for k in d.anims:
		var a = d.anims[k]
		if not a is Dictionary or not a.get("row") is float or not a.get("n") is float or a.n < 1 or (a.row + 1) * d.h > im.get_height() or a.n * d.w > im.get_width(): push_warning("Skipped character file " + path.get_file()); return null
	if info.is_empty(): info = d
	return ImageTexture.create_from_image(im)

func desk() -> bool: return agent.seated and agent.blend > 0.55 and agent.place.get("anim", "") in ["type", "nap"]

func row(n: String) -> Dictionary:
	## A sheet may start with a single standing pose; missing rows fall back to it. "sit" is the quiet part of the seated talk row.
	if n == "sit" and info.anims.has("sit_talk"): return {"row": info.anims.sit_talk.row, "n": 2, "fps": 1.2}
	return info.anims.get(n, info.anims.get(face + "_idle", info.anims.get("front_idle", info.anims.values()[0])))

func _pick(moving: bool, delta: Vector2) -> String:
	if moving:
		if absf(delta.x) * 1.0 > absf(delta.y) * (0.8 if face == "side" else 1.4): face = "side"; flip = delta.x < 0
		else: face = "front" if delta.y > 0 else "back"
		return face + ("_run" if agent.mode == "mission" and info.get("anims", {}).has(face + "_run") else "_walk")
	var talk: bool = agent.get_meta("talk", 0) > Time.get_ticks_msec()
	if not agent._exit.is_empty() and agent._exit.seat > 0.3: face = "front"; flip = false; return "wake" if agent._exit.kind == "bed" else "sit_down"
	if agent.seated: return _use(agent.place, talk)
	if agent.ack > 0.0: face = "front"; flip = false; return "mission_activate"
	if agent.state in ["Completing", "Setback"] and agent.mode == "free": face = "front"; flip = false; return "mission_complete" if agent.state == "Completing" else "ponder"
	if talk: face = "front"; flip = false; return "front_talk"
	return (face if face in ["side", "front", "back"] else "front") + "_idle"

func _use(s: Dictionary, talk: bool) -> String:
	## What the body does at an activity spot. Standing spots keep the way they face; seats face the viewer.
	if agent.activation > 0.0: face = "front"; flip = false; return "ability"
	if s.kind == "shower": face = "front"; flip = false; return "sit"
	var c := fmod(busy, 24.0); var seat: bool = s.get("seat", 0.0) > 0.3
	if not seat:
		var n: String = s.get("anim", "front_idle")
		if s.kind == "chat": n = "side_idle" if c < 9.0 else ("front_talk" if c < 17.0 else "social")
		if talk: n = "front_talk"
		elif agent.state == "Waiting for approval": n = "ponder"
		elif s.kind in ["pond", "inspect"] and c > 15.0: n = "ponder"
		if n == "browse": n = "back_idle"
		face = n.get_slice("_", 0) if n.get_slice("_", 0) in ["side", "back"] else "front"; flip = face == "side" and sin(s.yaw) < -0.1; return n
	face = "front"; flip = false
	if s.kind == "bed": return "sleep" if agent.blend >= 1.0 else "wake"
	if agent.blend < 1.0: return "sit_down"
	if talk: return "sit_talk"
	match s.kind:
		"work":                                         # at the own desk there is only work: reading while something is read, typing while something is made, still while waiting
			if agent.duty.get("do", "work") in ["approve", "queue", "stand"]: return "sit"
			var tool: String = agent.duty.get("tool", ""); var reads: bool = Brain.rx("^(Read|Search|Look|List|Find|Check|Show|Real)", tool) if tool not in ["", "Thinking"] else agent.slot_name in ["knowledge", "research", "oversight"] and c > 13.0
			return "read" if reads else ("work" if c > 6.0 and c < 11.0 else "type")
		"dine": return "eat" if s.anim == "eat" else ("sip" if c < 8.0 else ("sit" if c < 17.0 else "sit_talk"))
		"read": return "read"
		"console": return "game"
		"meeting_head": return "sit_talk"
		"meeting": return "sit_talk" if fmod(busy + s.id * 5.0, 15.0) < 4.0 else "sit"
		"lounge", "bench": return {"sit_read": "read", "sit_talk": "sit_talk"}.get(agent.on_arrive.get("act", ""), "sip" if c > 14.0 else "sit")
		"swing": return "read" if c > 12.0 else "sip"
		"chess": return "sip" if fmod(busy + s.id * 7.0, 16.0) > 11.0 else "sit"
	return "sit"

func _process(dt: float) -> void:
	var p := House.to_px(agent.global_position); var d := p - last; last = p; busy += dt
	var moving: bool = agent.anim.speed > 0.0 and not agent.seated
	var n := _pick(moving, d if d.length_squared() > 0.0001 else Vector2(0.0, 0.0001 if face == "front" else -0.0001) if face != "side" else Vector2(-1 if flip else 1, 0))
	if n != anim: anim = n; t = 0.0
	var wear := bath if bath and agent.seated and agent.place.get("kind", "") == "shower" else base
	if wear and sheet != wear: sheet = wear
	position = p.round(); z_index = int(p.y)
	if sheet == null: queue_redraw(); return
	var a := row(n)
	t += (d.x * d.x + pow(d.y * House.PX.x / House.PX.y, 2.0)) ** 0.5 / 112.0 * a.n if moving else dt * float(a.get("fps", 6))
	var f := int(t) % int(a.n)
	if n in ["ability", "mission_complete", "mission_activate"]: f = mini(int(t), int(a.n) - 1)
	elif n in ["sit_down", "wake"]: f = clampi(int((agent.blend if n == "sit_down" else 1.0 - agent.blend) * a.n), 0, int(a.n) - 1)
	position = p.round(); z_index = int(p.y)
	var at := Vector2i(p / 8.0).clamp(Vector2i.ZERO, light_map.get_size() - Vector2i.ONE); var l := light_map.get_pixelv(at)
	if sky: l = l.lerp(day_map.get_pixelv(at), sky.day)
	var v := Vector3(l.r, l.g, l.b) * 2.6; v = v * 0.62 + Vector3(0.40, 0.40, 0.43)
	if sky: v *= sky.tint
	mat.set_shader_parameter("light", (v * 16.0).round() / 16.0); mat.set_shader_parameter("glow", 0.55 if desk() else 0.0)
	low = 0
	if agent.seated and agent.blend > 0.55:
		var k: String = agent.place.get("kind", "")
		if SEAT.has(k): position.y += SEAT[k]; z_index += SEAT[k] + 14
		elif k == "shower": low = 58 if bath else 84; position.y += low - 16; z_index = int(p.y) + 40     # in the tub: shoulders up with a bath outfit, otherwise up to the chin
	frame = f; queue_redraw()

func _draw() -> void:
	if sheet == null:                                # no artwork supplied: a small light marks where this agent is
		var c := Color(agent.info.color).lerp(Color("ffe2b0"), 0.35)
		for i in 5: draw_rect(Rect2(-12 + absi(i - 2) * 4, i - 2, 24 - absi(i - 2) * 8, 1), Color(c, 0.22))
		for i in 7: draw_rect(Rect2(-3 + absi(i - 3), -43 + i, 7 - 2 * absi(i - 3), 1), c if i % 2 else c.lightened(0.3))
		return
	if anim == "": return
	var a := row(anim); var r := Rect2(frame * info.w, a.row * info.h, info.w, info.h)
	if not desk() and low == 0 and anim not in ["eat", "sleep", "game"]:
		for i in 5: draw_rect(Rect2(-17 + absi(i - 2) * 5, i - 2, 34 - absi(i - 2) * 10, 1), Color(0.01, 0.01, 0.03, 0.5))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(-1 if flip else 1, 1)); r.size.y -= low + info.h - info.oy if low else 0; draw_texture_rect_region(sheet, Rect2(Vector2(-info.ox, -info.oy), r.size), r)
	var h := held()
	if h != "": draw_texture(props[h], Vector2(65 - 22 - info.ox, 129 - 22 - info.oy))
	var k: String = "ack" if agent.ack > 0.0 and agent._exit.is_empty() else (agent.duty.get("do", "") if agent.seated and agent.activation <= 0.0 else "")
	if SIGN.has(k): _sign(k, top() - position + Vector2(0, -16))

func _sign(k: String, at: Vector2) -> void:
	## A small bubble: question mark = your answer is needed, hourglass = no free allowance or connection, dots = waits for a colleague.
	at = at.round(); draw_rect(Rect2(at + Vector2(-13, -12), Vector2(26, 24)), Color("15171b")); draw_rect(Rect2(at + Vector2(-12, -13), Vector2(24, 26)), Color("15171b")); draw_rect(Rect2(at + Vector2(-11, -11), Vector2(22, 22)), Color("eef1f4")); draw_rect(Rect2(at + Vector2(-2, 13), Vector2(4, 4)), Color("15171b"))
	for y in 7: for x in 7: if SIGN[k][y][x] == "#": draw_rect(Rect2(at + Vector2(-7 + x * 2, -7 + y * 2), Vector2(2, 2)), Color("23262c"))

func held() -> String:
	## The seated poses with both hands over the lap were drawn for something to be there. What it is depends on the spot, so nobody mimes.
	if not agent.seated or low > 0 or agent.blend < 1.0: return ""
	if agent.place.get("kind", "") == "work" and anim in ["type", "work", "sit", "sit_talk"]: return agent.slot_name if agent.slot_name in TOOLS else "laptop"
	if anim in ["type", "work"]: return "laptop"
	if anim in ["sit", "sit_talk"]: return {"lounge": "popcorn", "read": "popcorn", "console": "popcorn", "bench": "bento", "swing": "bento", "chess": "pieces", "dine": "noodles"}.get(agent.place.get("kind", ""), "laptop")
	return ""

func top() -> Vector2:
	if sheet == null: return position + Vector2(0, -52)
	return position + Vector2(0, -58 if anim in ["sleep", "nap"] else (-126 if anim in ["type", "sit", "sit_talk", "read", "sip", "eat", "game"] else -166))
