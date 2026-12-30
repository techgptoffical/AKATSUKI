class_name PixelWorld
extends CanvasLayer
## Draws the visible part of the house into a native-pixel canvas and shows it with whole-number scaling.
const DIR := "res://assets/pixel/"
var house := House.new()
var rig := PixelRig.new()
var vp := SubViewport.new()
var view := TextureRect.new()
var ambient: Array[PixelAmbient] = []
var tip := Label.new()
var ground: ColorRect             # continues the earth below the house; the night sky continues above it
var mug: Sprite2D
var cat := Sprite2D.new()
var sim: Simulation
var sky := DaySky.new()
var above: ColorRect
var sun := Sprite2D.new()
var beyond: Array[ColorRect] = []

func _ready() -> void:
	layer = -10; add_child(house); rig.house = house; rig.vp = vp; rig.view = view
	for i in 2: var bg := ColorRect.new(); bg.color = [Color8(6, 6, 12), Color8(20, 27, 39)][i]; bg.set_anchors_preset(Control.PRESET_FULL_RECT); bg.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(bg); above = above if above else bg; ground = bg
	add_child(sky)
	vp.size = Vector2i(960, 540); vp.disable_3d = true; vp.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST; vp.snap_2d_transforms_to_pixel = true; vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS; add_child(vp)
	view.texture = vp.get_texture(); var m := ShaderMaterial.new(); m.shader = load("res://shaders/downscale.gdshader"); m.set_shader_parameter("src", vp.get_texture()); view.material = m; view.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST; view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; view.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(view); add_child(rig)
	for l in house.data.layers:
		var s := Sprite2D.new(); s.texture = load(DIR + l.file); s.centered = false; s.position = Vector2(l.x, l.y); s.z_index = int(l.sort); sky.clad(s, DIR + l.file, l.file == "house/sky.png"); vp.add_child(s)
		if l.file == "studio/mug.png": mug = s
	sun.texture = load(DIR + "house/sun.png"); sun.centered = false; sun.position = Vector2(house.data.sun[0], house.data.sun[1]); sun.z_index = -5; sky.clad(sun, DIR + "house/sun.png"); vp.add_child(sun); _edges()
	cat.texture = load(DIR + "studio/cat.png"); cat.hframes = 8; cat.vframes = 2; cat.centered = false; cat.position = Vector2(house.data.cat[0] - 32, house.data.cat[1] - 37); cat.z_index = int(house.data.cat[1]) + 13; vp.add_child(cat)
	tip.add_theme_font_size_override("font_size", 12); tip.add_theme_color_override("font_color", Ui.TXT); var b := Ui.box(Color(Ui.SOLID, 0.94), 9, 9, Ui.EDGE, 4); tip.add_theme_stylebox_override("normal", b); tip.mouse_filter = Control.MOUSE_FILTER_IGNORE; tip.hide(); add_child(tip)

func _edges() -> void:
	## What lies beyond the picture: the garden and the sky carry on mirrored, the earth goes on below.
	var sz := house.size
	for l in house.data.layers.filter(func(x): return x.file in ["house/sky.png", "house/garden_back.png"]):
		var t: Texture2D = load(DIR + l.file)
		for x in ([l.x - sz.x, sz.x] if l.file != "house/garden_back.png" else [40.0 - t.get_width(), 40.0 - t.get_width() * 2.0, sz.x]):
			var s := Sprite2D.new(); s.texture = t; s.centered = false; s.flip_h = x > 40.0 - t.get_width() * 2.0; s.position = Vector2(x, l.y); s.z_index = int(l.sort); sky.clad(s, DIR + l.file, l.file == "house/sky.png"); vp.add_child(s)
	for i in 3:
		var tidy := Sprite2D.new(); tidy.texture = load(DIR + "house/sky.png"); tidy.centered = false; tidy.region_enabled = true; tidy.region_rect = Rect2(2860, 0, 300, 88 if i == 0 else 200); tidy.position = Vector2(-300 * (i + 1), 0); tidy.z_index = -5; sky.clad(tidy, DIR + "house/sky.png", true); vp.add_child(tidy)          # covers the mirrored tip of the roof
	for i in 2: var r := ColorRect.new(); r.position = [Vector2(-4000, -4000), Vector2(-4000, sz.y)][i]; r.size = Vector2(12000, 4000); r.z_index = -6; vp.add_child(r); beyond.append(r)

func connect_displays(s: Simulation) -> void:
	sim = s; var lm: Image = (load(DIR + "house/light.png") as Texture2D).get_image(); var ld: Image = (load(DIR + "house/light_day.png") as Texture2D).get_image()
	for a in sim.agents: var r := PixelResident.new(); r.sky = sky; r.day_map = ld; r.setup(a, Simulation.cast_dir().path_join(a.slot_name), lm); vp.add_child(r); rig.residents[a.slot_name] = r
	for q in house.data.screens: var d := PixelScreen.new(); d.kind = q[0]; d.rect = Rect2(q[1], q[2], q[3], q[4]); d.sim = sim; d.who = rig.residents.engineering; d.z_index = int(q[5]); vp.add_child(d)
	for p in ["back", "front", "rain"]: var a := PixelAmbient.new(); a.part = p; a.sky = sky; a.data = house.data; a.residents = rig.residents; a.z_index = {"back": 2, "front": 1790, "rain": -4}[p]; vp.add_child(a); ambient.append(a)
	rig.shot("house"); rig.snap()

func quality(q: int) -> void:
	for a in ambient: a.density = [0.0, 0.6, 1.0][q]

func suspend(on: bool) -> void:
	visible = not on; vp.render_target_update_mode = SubViewport.UPDATE_DISABLED if on else SubViewport.UPDATE_ALWAYS; vp.process_mode = Node.PROCESS_MODE_DISABLED if on else Node.PROCESS_MODE_INHERIT

func agent_at(q: Vector2) -> String:
	var p := rig.to_art(q); var best := ""; var d := 40.0 if rig.overview() else 26.0
	for k in rig.residents:
		var r: PixelResident = rig.residents[k]
		if r.sheet: if Rect2(r.position.x - 24, r.top().y, 48 + (30 if r.desk() else 0), r.position.y - r.top().y).has_point(p): return k
		elif p.distance_to(r.position + Vector2(0, -40)) < d: d = p.distance_to(r.position + Vector2(0, -40)); best = k
	return best

func spot_at(q: Vector2) -> Dictionary:
	var p := rig.to_art(q); var found := {}
	for s in house.slots:
		if s.area.has_point(p) and (found.is_empty() or (found.taken != "" and s.taken == "" and s.title == found.title) or s.area.get_area() < found.area.get_area()): found = s
	return found

func hover(q: Vector2, inside: bool) -> void:
	## Seen from afar, or over a neighbouring room, the pointer picks rooms. Inside a room it picks objects.
	var id := rig.room_at(rig.to_art(q)) if inside and agent_at(q) == "" else ""; var s := {}
	if id != "" and (rig.overview() or (rig.room_id != "" and rig.room_id != id)): s = {"area": house.rooms[id].rect.grow(-3), "title": house.rooms[id].name}
	elif id != "": s = spot_at(q)
	if not ambient.is_empty(): ambient[1].hover = s.get("area", Rect2()); ambient[1].thick = 3 if rig.overview() else 1
	tip.visible = not s.is_empty()
	if tip.visible: tip.text = s.title; tip.reset_size(); tip.position = q + Vector2(14, 16)

func _process(_d: float) -> void:
	if sim == null: return
	above.color = sky.above(); ground.color = Color8(20, 27, 39).lerp(Color8(52, 66, 84), sky.day); ground.offset_top = view.position.y + view.size.y - 1.0
	sun.modulate.a = sky.high(); sun.visible = sun.modulate.a > 0.01; beyond[0].color = above.color; beyond[1].color = ground.color
	var e: PixelResident = rig.residents.engineering; mug.visible = e.sheet == null or e.anim != "sip"; var near := false
	for a in sim.agents: if a.place.get("kind", "") == "cat" and a.seated: near = true
	cat.frame = int(sim.bus.clock * (7.0 if near else 3.0)) % 8 + (8 if near else 0)
