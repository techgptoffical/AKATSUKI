shader_type canvas_item;
// Exact area average at any scale: nothing is dropped or doubled, and enlarged art pixels keep sharp, even edges.
uniform sampler2D src : source_color, filter_nearest, repeat_disable;
uniform float k = 1.0;            // art pixels per screen pixel
uniform float dim = 0.0;          // how far everything outside the framed room is darkened
uniform vec4 lit = vec4(0.0);     // the framed room, in art pixels: left, top, right, bottom

void fragment() {
	vec2 sz = vec2(textureSize(src, 0)); vec2 lo = UV * sz - 0.5 * k; vec2 hi = lo + k; vec3 sum = vec3(0.0); float n = 0.0; int c = int(ceil(k)) + 1;
	for (int y = 0; y < c; y++) for (int x = 0; x < c; x++) {
		vec2 p = floor(lo) + vec2(float(x), float(y)); vec2 o = max(min(p + 1.0, hi) - max(p, lo), vec2(0.0)); float w = o.x * o.y;
		if (w > 0.0) { sum += texelFetch(src, ivec2(clamp(p, vec2(0.0), sz - 1.0)), 0).rgb * w; n += w; }
	}
	vec2 a = UV * sz; vec2 d = max(max(lit.xy - a, a - lit.zw), vec2(0.0));
	COLOR = vec4(sum / n * mix(1.0, 0.22, dim * smoothstep(0.0, 10.0, length(d))), 1.0);
}
