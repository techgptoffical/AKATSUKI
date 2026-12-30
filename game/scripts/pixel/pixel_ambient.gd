class_name PixelAmbient
extends Node2D
## Small living details at native pixels: rain, steam, LEDs, fire, bubbles, falling leaves, fireflies, ripples, the hover frame and ability effects.
var data: Dictionary
var residents := {}
var density := 1.0
var hover := Rect2()
var thick := 1
var part := ""
var sky: DaySky
var t := 0.0
var seen := Rect2()

func _process(dt: float) -> void: t += dt; seen = Rect2(-get_viewport().canvas_transform.origin, get_viewport_rect().size); queue_redraw()
func h(i: int) -> float: return fposmod(sin(i * 127.1 + 11.7) * 43758.5453, 1.0)
func dot(x: float, y: float, c: Color, w := 1, hh := 1) -> void: draw_rect(Rect2(floorf(x), floorf(y), w, hh), c)

func _draw() -> void:
	if part == "rain":                                   # drawn between the sky and the house, so the same rain is seen in the garden and through every window
		if sky.wet > 0.01 and density > 0.0:
			var a := seen.intersection(Rect2(0, 0, 3160, 1690)); var n := int(a.size.x * a.size.y / 900.0 * density * sky.wet)
			for i in mini(n, 2600): var y := fposmod(h(i) * 1900.0 + t * (420.0 + h(i + 3) * 260.0), a.size.y); dot(a.position.x + h(i + 40) * a.size.x, a.position.y + y, Color(0.72, 0.80, 0.92, 0.16 + h(i + 9) * 0.22), 1, 6 + i % 7)
		return
	if part == "back":
		var k := 0
		for f in data.fx:
			var r := House.rect(f.slice(1)); k += 100
			if density > 0.0 and seen.intersects(r): _fx(f[0], r, k)
		for i in data.leds.size():
			var l: Array = data.leds[i]
			if not seen.has_point(Vector2(l[0], l[1])): continue
			var on := fposmod(t * (0.4 + h(i) * 2.6) + h(i + 7), 1.0) < 0.55; dot(l[0], l[1], [Color("6fc48a"), Color("e0a660"), Color("7fb0dc")][i % 3] if on else Color("1a2228"), 2, 1)
		return
	for s in data.steam: if density > 0.0 and seen.has_point(Vector2(s[0], s[1])): _steam(s)
	if hover.size.x > 0:
		var r := hover; var c := Color("f5f6f7")
		for k in [[r.position, 1, 1], [Vector2(r.end.x, r.position.y), -1, 1], [Vector2(r.position.x, r.end.y), 1, -1], [r.end, -1, -1]]:
			var n := 7 if thick == 1 else 26
			draw_rect(Rect2(k[0], Vector2(n * k[1], thick * k[2])).abs(), c); draw_rect(Rect2(k[0], Vector2(thick * k[1], n * k[2])).abs(), c)
	for k in residents: var r: PixelResident = residents[k]; if r.agent.activation > 0.0 and r.agent.seated: _ability(r.position, 3.0 - r.agent.activation, Color(r.agent.info.color).lightened(0.25))

func _fx(kind: String, r: Rect2, k: int) -> void:
	var p := r.position; var s := r.size
	match kind:
		"fire":
			for i in int(46 * density): var f := fposmod(t * (0.7 + h(i) * 0.9) + h(i + 9), 1.0); var x := 0.5 + (h(i + 30) - 0.5) * 0.85 * (1.0 - f * 0.8); dot(p.x + x * s.x + sin(t * 6.0 + i) * 1.5, p.y + s.y * (0.86 - f * 0.8), Color("ffe08a").lerp(Color("c23a1c"), f) * Color(1, 1, 1, 1.0 - f * f), 2 + int((1.0 - f) * 3), 2 + int((1.0 - f) * 3))
		"bubbles": for i in int(18 * density): var f := fposmod(t * (0.10 + h(i) * 0.12) + h(i + 9), 1.0); dot(p.x + 4 + h(i + 20) * (s.x - 8) + sin(t + i) * 2.0, p.y + s.y * (1.0 - f), Color(0.75, 1.0, 0.8, 0.7), 1 + i % 2, 1 + i % 2)
		"leaves": for i in int(16 * density): var f := fposmod(t * (0.035 + h(i) * 0.03) + h(i + 9), 1.0); dot(p.x + h(i + 20) * s.x + sin(t * 0.8 + i) * 18.0, p.y + 60 + f * (s.y - 60), Color("b0444c") * Color(1, 1, 1, minf(1.0, (1.0 - f) * 6.0)), 3, 2 if fposmod(t * 1.7 + i, 1.0) < 0.5 else 1)
		"flies": for i in int(26 * density * (1.0 - sky.day)): dot(p.x + h(i) * s.x + sin(t * 0.5 + i * 2.0) * 22.0, p.y + h(i + 9) * s.y + cos(t * 0.7 + i) * 12.0, Color(0.95, 1.0, 0.55, 0.85 * maxf(0.0, sin(t * 1.3 + i * 1.9))), 2, 2)
		"ripple": for i in 3: var f := fposmod(t * 0.22 + i / 3.0, 1.0); for n in 44: var a := n / 44.0 * TAU; dot(p.x + s.x * (0.3 + 0.2 * i) + cos(a) * 26.0 * f, p.y + s.y / 2.0 + sin(a) * 6.0 * f, Color(0.6, 0.8, 0.95, 0.4 * (1.0 - f)), 2, 1)

func _steam(at: Array) -> void:
	for i in 9: var f := fposmod(t * 0.35 + i / 9.0, 1.0); dot(at[0] + sin(t * 1.4 + f * 6.0 + i) * (1.0 + f * 2.5), at[1] - f * 20.0, Color(0.9, 0.88, 0.85, 0.34 * (1.0 - f)), 1 + int(f * 2.0), 1)

func _ability(o: Vector2, u: float, tone: Color) -> void:
	## Tiles are pulled in, lock into a frame, and light up in the agent's colour.
	var k := smoothstep(0.2, 1.3, u); var out := smoothstep(2.6, 3.0, u); var amb := Color("f3b860")
	for i in 72:
		var a := i / 72.0 * TAU + t * 0.9
		if i % 6 < 4: dot(o.x + cos(a) * 50 * k, o.y + sin(a) * 13 * k, Color(tone if i % 12 < 6 else amb, 0.8 * (1.0 - out)), 2, 1)
	for i in 20:
		var side := -1 if i % 2 == 0 else 1; var goal := o + Vector2(side * (40 + (i / 2 % 2) * 13), -142 + (i / 4) * 15); var a := h(i) * TAU
		var p := (goal + Vector2(cos(a), sin(a)) * 90.0 * (1.0 - smoothstep(h(i + 20) * 0.7, 0.8 + h(i + 20) * 0.8, u)) + Vector2(0, -34 * out)).round(); var c := Color(tone if i % 3 else amb, (0.35 + 0.6 * k) * (1.0 - out))
		draw_rect(Rect2(p, Vector2(11, 11)), Color(0.05, 0.13, 0.17, 0.75 * (1.0 - out))); draw_rect(Rect2(p + Vector2(0.5, 0.5), Vector2(10, 10)), c, false, 1.0)
		for n in 3: dot(p.x + 3, p.y + 3 + n * 2, c, 2 + int(h(i * 3 + n + int(t * 5.0)) * 5), 1)
