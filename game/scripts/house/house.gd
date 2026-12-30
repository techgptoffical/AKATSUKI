class_name House
extends Node3D
## The residence as the simulation sees it: rooms, activity spots, footprints and grid navigation, all read from house.json,
## which the art tools write while drawing the furniture. Coordinates are metres; to_px maps them onto the artwork.
signal nav_ready
const FILE := "res://assets/pixel/house/house.json"
const PX := Vector2(92, 55)       # native pixels per metre, across and into the room
const CELL := 8.0
var data: Dictionary
var rooms := {}                   # id -> {name, agent, centre, rect (native pixels)}
var slots: Array[Dictionary] = []
var size := Vector2.ZERO
var grid := AStarGrid2D.new()

static func to_world(p: Vector2) -> Vector3: return Vector3(p.x / PX.x, 0, p.y / PX.y)
static func to_px(p: Vector3) -> Vector2: return Vector2(p.x * PX.x, p.z * PX.y)
static func rect(a: Array) -> Rect2: return Rect2(a[0], a[1], a[2], a[3])

func _ready() -> void:
	data = JSON.parse_string(FileAccess.get_file_as_string(FILE)); size = Vector2(data.size[0], data.size[1])
	for r in data.rooms: rooms[r.id] = {"name": r.name, "agent": r.agent, "centre": to_world(Vector2(r.x + r.w / 2, r.floor + 40)), "rect": Rect2(r.x, r.y, r.w, r.h)}
	for s in data.slots:
		slots.append({"id": slots.size(), "room": s.room, "type": s.kind, "kind": s.kind, "owner": s.owner, "pos": to_world(Vector2(s.x, s.y)), "yaw": deg_to_rad(s.face), "act": s.act, "seat": float(s.seat), "approach": to_world(Vector2(s.ax, s.ay)), "taken": "", "anim": s.anim, "area": rect(s.area), "title": s.title})
	_navigation(); nav_ready.emit.call_deferred()

func _navigation() -> void:
	grid.region = Rect2i(0, 0, int(size.x / CELL) + 1, int(size.y / CELL) + 1); grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES; grid.update(); grid.fill_solid_region(grid.region, true)
	for w in data.walk: _mark(rect(w), false)
	for s in data.solids: _mark(rect(s).grow_individual(14, 2, 14, 3), true)
	for f in data.stairs:                            # a flight is a walkable strip between its foot points
		for i in 2:
			var a := Vector2(f[i][0], f[i][1]); var b := Vector2(f[i + 1][0], f[i + 1][1]); var box := Rect2(a, Vector2.ZERO).expand(b).grow(16)
			for x in range(int(box.position.x / CELL), int(box.end.x / CELL) + 1):
				for y in range(int(box.position.y / CELL), int(box.end.y / CELL) + 1):
					var p := Vector2(x, y) * CELL
					if Geometry2D.get_closest_point_to_segment(p, a, b).distance_to(p) < 12.0: grid.set_point_solid(Vector2i(x, y), false)

func _mark(r: Rect2, solid: bool) -> void:
	var a := Vector2i((r.position / CELL).ceil()); var b := Vector2i((r.end / CELL).floor()); grid.fill_solid_region(Rect2i(a, b - a + Vector2i.ONE).intersection(grid.region), solid)

func _free(p: Vector2) -> Vector2i:
	var c := Vector2i((p / CELL).round()).clamp(grid.region.position, grid.region.end - Vector2i.ONE); var best := c; var d := 1e9
	if not grid.is_point_solid(c): return c
	for x in range(-9, 10):
		for y in range(-9, 10):
			var n := c + Vector2i(x, y)
			if grid.region.has_point(n) and not grid.is_point_solid(n) and Vector2(x, y).length() < d: d = Vector2(x, y).length(); best = n
	return best

func _clear(a: Vector2, b: Vector2) -> bool:
	var n := int(a.distance_to(b) * 2.0) + 1
	for i in n + 1:
		if grid.is_point_solid(Vector2i(a.lerp(b, float(i) / n).round())): return false
	return true

func find_path(a: Vector3, b: Vector3) -> PackedVector3Array:
	var ids := grid.get_id_path(_free(to_px(a)), _free(to_px(b))); var out := PackedVector3Array(); var up := Vector3(0, 0.17, 0)
	if ids.is_empty(): return out
	out.append(Vector3(a.x, 0.17, a.z)); var i := 0
	while i < ids.size() - 1:                       # pull the path straight wherever nothing is in the way
		var j := i + 1; var step := 32
		while step > 0:
			if j + step < ids.size() and _clear(ids[i], ids[j + step]): j += step
			else: step /= 2
		i = j; out.append(to_world(Vector2(ids[i]) * CELL) + up)
	out.append(Vector3(b.x, 0.17, b.z)); return out

func spawn(i: int) -> Vector3:
	var open := slots.filter(func(s): return s.kind in ["window", "lounge", "browse", "inspect", "bench", "arcade", "pond"]); return open[(i * 5) % open.size()].approach
