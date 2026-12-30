class_name PixelRig
extends Node
## The view onto the house: the overview, one room fitted to the free space, a followed agent, or a free zoom.
## Any scale is drawn as an exact area average, so art pixels stay sharp-edged and even.
const SHOTS := {"studio": [Vector2(1720, 730), 0], "code": [Vector2(1760, 744), 2], "board": [Vector2(1824, 646), 2], "table": [Vector2(360, 800), 1], "lounge": [Vector2(2040, 860), 1]}
var house: House
var target := Vector2.ZERO
var want := 0.0                   # screen pixels per art pixel; 0 is the overview
var room_id := ""                 # the room being framed, kept fitted while panels open and close
var follow: PixelResident
var area := Rect2(0, 0, 1, 1)
var view: TextureRect
var vp: SubViewport
var residents := {}
var _c := Vector2.ZERO
var _z := 0.0
var _dim := 0.0
var _lit := Rect2()

const EDGE := Vector2(680, 80)      # how much is drawn beyond the picture, so no view ever shows an end

func base() -> int: return maxi(2, roundi(win().y / 540.0))
func has_view(id: String) -> bool: return id == "house" or SHOTS.has(id) or house.rooms.has(id)
func overview() -> bool: return want == 0.0 and room_id == "" and follow == null
func shot(id: String) -> void:
	follow = null; room_id = ""
	if id == "house": want = 0.0; target = house.size / 2.0
	elif SHOTS.has(id): target = SHOTS[id][0]; want = base() + SHOTS[id][1]
	else: room_id = id
func track(a: Agent, _yaw := 0.0) -> void: room_id = ""; follow = residents[a.slot_name]; want = base()
func snap() -> void: _aim(); _c = target; _z = goal(); _dim = 1.0 if room_id != "" else 0.0
func win() -> Vector2: return Vector2(view.get_window().size)
func ratio() -> float: return win().x / view.get_viewport_rect().size.x       # screen pixels per interface unit
func _fit(s: Vector2) -> float: var f := area.size * win() / s; return clampf(minf(f.x, f.y), 0.15, 8.0)
func goal() -> float:
	if room_id == "": return want if want > 0.0 else minf(_fit(house.size), 1.0)
	var z := _fit(house.rooms[room_id].rect.grow(5).size); return roundf(z) if absf(z - roundf(z)) < 0.04 else z
func scale() -> float: return _z if _z > 0.0 else goal()
func settled() -> bool: return absf(_z - goal()) < 0.0001
func _free(z: float) -> void: follow = null; room_id = ""; want = z
func nudge(e: int, at: Vector2) -> void:
	var p := to_art(at); var from := want if want > 0.0 else _z; var z := floorf(from + 0.01) + 1.0 if e > 0 else ceilf(from - 0.01) - 1.0
	if z < 1.0: shot("house"); return
	_free(minf(z, base() + 3)); target = p - (at * ratio() - (area.position + area.size / 2.0) * win()) / want
func pan(d: Vector2) -> void:
	if overview(): return
	_free(scale()); target = _c - d * ratio() / scale(); _c = target

func _aim() -> void:
	if follow: target = follow.position + Vector2(0, -84)
	elif room_id != "": target = house.rooms[room_id].rect.get_center()

func _origin() -> Vector2:
	var z := scale(); var f := Rect2(area.position * win(), area.size * win()); var o := f.get_center() - _c * z; var sz := house.size * z
	if room_id == "" and settled():
		for i in 2:
			if sz[i] <= f.size[i]: o[i] = f.position[i] + (f.size[i] - sz[i]) / 2.0
			else: o[i] = clampf(o[i], f.end[i] - sz[i], f.position[i])
	return o.round()

func _process(dt: float) -> void:
	_aim(); var g := goal(); var e := 1.0 - exp(-minf(dt, 0.05) * 7.0)
	if _z <= 0.0: _z = g
	if room_id == "": var f := area.size * win() / g / 2.0; target = Vector2(house.size.x / 2.0 if f.x * 2.0 >= house.size.x else clampf(target.x, f.x, house.size.x - f.x), house.size.y / 2.0 if f.y * 2.0 >= house.size.y else clampf(target.y, f.y, house.size.y - f.y))
	_c = _c.lerp(target, e); _z = exp(lerpf(log(_z), log(g), e))
	if absf(_z / g - 1.0) < 0.002: _z = g
	if room_id != "": _lit = house.rooms[room_id].rect
	_dim = lerpf(_dim, 1.0 if room_id != "" else 0.0, e)
	var z := scale(); var o := _origin(); var whole := z < 1.0 or not settled()              # draw everything while moving, only the visible part once at rest
	var need := Vector2i(house.size + EDGE + Vector2(330, 80)) if whole else Vector2i((win() / z).ceil()) + Vector2i(2, 2)
	if vp.size != need: vp.size = need
	var a := -EDGE if whole else (-o / z).floor(); var l := _lit.grow(6)
	vp.canvas_transform = Transform2D(0.0, -a); view.size = Vector2(vp.size) * z / ratio(); view.position = (o + a * z) / ratio()
	view.material.set_shader_parameter("k", 1.0 / z); view.material.set_shader_parameter("dim", _dim); view.material.set_shader_parameter("lit", Vector4(l.position.x - a.x, l.position.y - a.y, l.end.x - a.x, l.end.y - a.y))

func to_ui(p: Vector2) -> Vector2: return (_origin() + p * scale()) / ratio()
func to_art(q: Vector2) -> Vector2: return (q * ratio() - _origin()) / scale()
func head(a: Agent) -> Vector2: return to_ui(residents[a.slot_name].top())
func room_at(p: Vector2) -> String:
	if house.rooms.stairs.rect.has_point(p): return "stairs"
	for id in house.rooms: if house.rooms[id].rect.has_point(p): return id
	return ""
func room_of(a: Agent) -> String: return room_at(House.to_px(a.global_position))
