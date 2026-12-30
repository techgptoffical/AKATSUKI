class_name Glass
## Frosted glass. "float" blurs what is really behind it on the screen, bends it slightly at the rim, catches light from above and casts a soft
## shadow. "pane" is the quiet inner surface of a page: the same rim and sheen without its own blur. One draw call each.
const GROW := 44.0
const HEAD := "shader_type canvas_item;
uniform vec2 size = vec2(100.0); uniform float r = 22.0; uniform float rim = 1.0; varying vec2 p;
void vertex() { p = VERTEX; }
float sd(vec2 q, vec2 b, float k) { vec2 d = abs(q) - b + k; return length(max(d, vec2(0.0))) + min(max(d.x, d.y), 0.0) - k; }
float noise(vec2 q) { return fract(sin(dot(floor(q), vec2(12.9898, 78.233))) * 43758.5453); }
"
const FLOAT := HEAD + "uniform sampler2D scr : hint_screen_texture, filter_linear_mipmap, repeat_disable; uniform vec4 tint = vec4(0.075, 0.08, 0.088, 0.6); uniform float lod = 3.6; uniform float spread = 26.0; uniform float sat = 0.45; uniform float dark = 0.34; uniform float glow = 1.0;
void fragment() {
	vec2 h = size * 0.5; float k = min(r, min(h.x, h.y)); float d = sd(p - h, h, k); vec2 n = normalize(vec2(dFdx(d), dFdy(d)) + vec2(0.00001)); float inside = clamp(0.5 - d, 0.0, 1.0);
	float fall = clamp(1.0 - sd(p - h - vec2(0.0, 10.0), h, k) / 40.0, 0.0, 1.0); float shade = dark * fall * fall * step(0.0, d + 1.0);
	vec3 c = vec3(0.0);
	if (inside > 0.0) {
		vec2 bend = -n * smoothstep(16.0, 0.0, -d) * 12.0;
		for (int i = 0; i < 12; i++) { float a = float(i) * 2.39996; float q = sqrt((float(i) + 0.5) / 12.0) * spread; c += textureLod(scr, SCREEN_UV + (vec2(cos(a), sin(a)) * q + bend) * SCREEN_PIXEL_SIZE, lod).rgb; }
		c /= 12.0; c = mix(vec3(dot(c, vec3(0.299, 0.587, 0.114))), c, sat); c = mix(c, tint.rgb, tint.a);
		float up = dot(n, vec2(-0.45, -0.89)); float line = smoothstep(1.6, 0.0, abs(d + 0.8)); float t = clamp(p.y / max(size.y, 1.0), 0.0, 1.0);
		c += rim * line * mix(0.05, 0.3, smoothstep(-0.2, 1.0, up)) + rim * line * 0.06 * smoothstep(0.5, 1.0, -up); c += glow * 0.03 * smoothstep(120.0, 0.0, p.y) + (noise(p * 1.7) - 0.5) * 0.012;
	}
	float a = max(inside, shade * (1.0 - inside)); COLOR = vec4(c * inside / max(a, 0.0001), a * COLOR.a);
}"
const PANE := HEAD + "uniform float fill = 0.05; void fragment() { vec2 h = size * 0.5; float d = sd(p - h, h, min(r, min(h.x, h.y))); vec2 n = normalize(vec2(dFdx(d), dFdy(d)) + vec2(0.00001)); float line = smoothstep(1.4, 0.0, abs(d + 0.7)); float up = smoothstep(-0.3, 1.0, dot(n, vec2(-0.3, -0.95)));
	float a = fill + 0.018 * smoothstep(90.0, 0.0, p.y) + rim * line * mix(0.025, 0.13, up); COLOR = vec4(vec3(1.0), a * clamp(0.5 - d, 0.0, 1.0) * COLOR.a); }"
const VEIL := "shader_type canvas_item; uniform sampler2D scr : hint_screen_texture, filter_linear_mipmap, repeat_disable; uniform float on = 1.0;
float noise(vec2 q) { return fract(sin(dot(floor(q), vec2(12.9898, 78.233))) * 43758.5453); }
void fragment() { vec3 c = vec3(0.0); for (int i = 0; i < 16; i++) { float a = float(i) * 2.39996; float q = sqrt((float(i) + 0.5) / 16.0) * 74.0 * on; c += textureLod(scr, SCREEN_UV + vec2(cos(a), sin(a)) * q * SCREEN_PIXEL_SIZE, 5.2 * on).rgb; }
	c /= 16.0; float g = dot(c, vec3(0.299, 0.587, 0.114)); vec3 m = mix(vec3(g), c, 0.12); vec3 deep = vec3(0.052, 0.055, 0.06) + m * 0.17 + 0.02 * (1.0 - UV.y); COLOR = vec4(mix(c, deep, on) + (noise(FRAGCOORD.xy) - 0.5) * 0.008, 1.0); }"
static var _shaders := {}

static func shader(kind: String) -> Shader:
	if not _shaders.has(kind): var s := Shader.new(); s.code = {"float": FLOAT, "pane": PANE, "veil": VEIL}[kind]; _shaders[kind] = s
	return _shaders[kind]

static func on(p: PanelContainer, pad := 14.0, r := 22.0, kind := "float", more := {}) -> PanelContainer:
	## Turns a panel into glass. The material draws only the surface: its children are not touched.
	var s := StyleBoxFlat.new(); s.bg_color = Color.WHITE; s.anti_aliasing = false; s.set_content_margin_all(pad); s.set_expand_margin_all(GROW if kind == "float" else 0.0); p.add_theme_stylebox_override("panel", s)
	var m: ShaderMaterial = p.get_meta("glass") if p.has_meta("glass") else ShaderMaterial.new(); m.shader = shader(kind); m.set_shader_parameter("r", r)
	for k in more: m.set_shader_parameter(k, more[k])
	if not p.has_meta("glass"): p.set_meta("glass", m); p.material = m; p.resized.connect(func(): m.set_shader_parameter("size", p.size))
	m.set_shader_parameter("size", p.size); return p

static func again() -> BackBufferCopy: var b := BackBufferCopy.new(); b.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT; return b      # what comes after this sees everything drawn before it
