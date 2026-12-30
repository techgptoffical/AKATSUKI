class_name DaySky
extends Node
## The clock and the weather outside. One state for the whole house: every window, the garden, lamps, characters and rain sound follow it.
signal turned(phase: String)
const LAYER := "shader_type canvas_item; uniform sampler2D day_tex : source_color, filter_nearest; uniform sampler2D dusk_tex : source_color, filter_nearest; uniform float day = 0.0; uniform float dusk = 0.0; uniform vec3 tint = vec3(1.0); uniform float lift = 0.0; uniform bool two = false; uniform bool three = false; void fragment() { vec4 c = texture(TEXTURE, UV); if (three) { vec4 u = texture(dusk_tex, UV); c.rgb = mix(c.rgb, u.rgb, dusk); } if (two) { vec4 d = texture(day_tex, UV); c.rgb = mix(c.rgb, d.rgb, day); } COLOR = vec4(pow(c.rgb, vec3(1.0 - lift)) * tint, c.a); }"
var mode := "auto"              # auto = this PC's local time, or a fixed hour chosen in Settings
var hour := 12.0
var weather := "clear"          # clear or rain, chosen in Settings
var day := 1.0                  # how much daylight, 0..1
var dusk := 0.0                 # how much of the sunrise or sunset sky, 0..1
var wet := 0.0                  # rain strength, eased in and out
var tint := Vector3.ONE
var phase := ""
var mats: Array[ShaderMaterial] = []
var skies: Array[ShaderMaterial] = []
var plain: Array[ShaderMaterial] = []
static var shader: Shader

func clad(s: Sprite2D, file: String, sky := false) -> void:
	## Gives a layer its daylight version where one was drawn; other layers only take the colour of the light.
	if shader == null: shader = Shader.new(); shader.code = LAYER
	var m := ShaderMaterial.new(); m.shader = shader; s.material = m; var d := file.trim_suffix(".png") + "_day.png"
	if ResourceLoader.exists(d): m.set_shader_parameter("day_tex", load(d)); m.set_shader_parameter("two", true)
	if sky: m.set_shader_parameter("dusk_tex", load(file.trim_suffix(".png") + "_dusk.png")); m.set_shader_parameter("three", true); skies.append(m)
	elif file.ends_with("sun.png"): skies.append(m)
	elif ResourceLoader.exists(d): mats.append(m)
	else: plain.append(m)

static func bump(h: float, at: float, w: float) -> float: return clampf(1.0 - absf(h - at) / w, 0.0, 1.0)
static func light_at(h: float) -> Dictionary:
	## Sunrise about 6:00, sunset about 18:30.
	var d := smoothstep(6.0, 8.0, h) * (1.0 - smoothstep(16.8, 18.9, h)); var u := maxf(smoothstep(5.0, 6.2, h) * (1.0 - smoothstep(20.0, 21.0, h)) if h < 12.0 else 1.0 - smoothstep(18.9, 20.2, h), 0.0)
	var w := maxf(bump(h, 7.0, 2.2), bump(h, 17.8, 2.4)); return {"day": d, "dusk": u, "tint": Vector3.ONE.lerp(Vector3(1.10, 0.97, 0.80) if h < 12.0 else Vector3(1.14, 0.92, 0.74), w * 0.75), "phase": "night" if h < 5.0 or h >= 20.2 else ("morning" if h < 11.0 else ("afternoon" if h < 16.5 else "evening"))}

func now_hour() -> float: var t := Time.get_time_dict_from_system(); return t.hour + t.minute / 60.0 + t.second / 3600.0
func _process(dt: float) -> void:
	if mode == "auto": hour = now_hour()
	wet = move_toward(wet, 1.0 if weather == "rain" else 0.0, dt * 0.4); var l := light_at(hour); day = l.day * (1.0 - 0.35 * wet); dusk = l.dusk * (1.0 - 0.6 * wet); tint = (l.tint as Vector3).lerp(Vector3(0.90, 0.95, 1.02), wet * 0.6)
	for m in skies: m.set_shader_parameter("day", l.day); m.set_shader_parameter("dusk", dusk); m.set_shader_parameter("tint", Vector3.ONE.lerp(Vector3(0.62, 0.66, 0.72), wet))
	for m in mats: m.set_shader_parameter("day", day); m.set_shader_parameter("tint", tint); m.set_shader_parameter("lift", 0.22 * day)
	for m in plain: m.set_shader_parameter("tint", tint * (1.0 + 0.06 * day)); m.set_shader_parameter("lift", 0.18 * day)
	if l.phase != phase: phase = l.phase; turned.emit(phase)
func high() -> float: return smoothstep(0.8, 1.0, light_at(hour).day) * (1.0 - wet)          # the sun high in the sky: gone near sunrise, sunset and in rain
func above() -> Color: return Color8(11, 11, 22).lerp(Color8(43, 32, 71), dusk).lerp(Color8(72, 132, 192), light_at(hour).day) * Color(1, 1, 1).lerp(Color(0.62, 0.66, 0.72), wet)
