extends Node
## Entry point: the house, its eleven agents, their AI, the interface, picking and background behaviour.
var world := PixelWorld.new()
var sim := Simulation.new()
var shell := Shell.new()
var companion: Companion
var hidden := false
var ai := AiRouter.new()
var sound := Sound.new()
var brain := Brain.new()
var flows := Flows.new()
var voice := Voice.new()
var live := LiveTalk.new()
var front := Front.new()
var cloud := Cloud.new()
var watch := Watch.new()

func _ready() -> void:
	RenderingServer.set_default_clear_color(Color(0, 0, 0, 0)); get_viewport().disable_3d = true; get_tree().auto_accept_quit = true; get_window().min_size = Vector2i(1024, 640); add_child(world); add_child(sim); sim.begin(world.house); world.connect_displays(sim)
	var logo := Shell.own_logo()
	if logo: logo.resize(256, 256, Image.INTERPOLATE_LANCZOS); DisplayServer.set_icon(logo)
	var tool := ""
	for t in ["tour", "perf", "poses"]: if "--" + t in OS.get_cmdline_user_args(): tool = t
	var root := "user://"
	if tool != "":                                             # checks never touch the owner's keys, memories or missions
		root = "user://test/"; _forget_tests(); DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(root))
	Lang.dir = root + "lang/"; ai.store = root + "ai.json"; ai.vault_file = root + "keys.dat" if tool != "" else ai.vault_file; brain.memory.root = root + "agents"; brain.may_file = root + "permissions.json"; flows.file = root + "workflows.json"; voice.file = root + "voice.json"
	var people: Array = sim.agents.map(func(a): return a.info); add_child(ai); add_child(flows); add_child(brain); sim.provider.setup(ai, people, root + "missions", ProjectSettings.globalize_path(root + "out") if tool != "" else ""); sim.provider.brain = brain; brain.setup(ai, sim.provider, people, flows)
	var extra := _aliases(); add_child(voice); add_child(front); front.setup(brain, voice, sim, extra); voice.setup(ai, brain.desk, people, front.called); add_child(live); live.setup(voice, brain, front); voice.live = live; live.ended.connect(voice.live_over); brain.roman = DisplayServer.tts_get_voices_for_language("hi").is_empty(); add_child(sound); sound.setup(world, sim)
	add_child(cloud); brain.cloud = cloud; front.cloud = cloud; add_child(shell); shell.setup(world, sim, brain, front, voice, ai, sound, root + "settings.json", cloud); ai.setup(); cloud.setup(ai, brain, sim.provider, root); get_window().files_dropped.connect(shell.dropped)
	shell.pick_agent.connect(pick); shell.view_room.connect(func(id): world.rig.shot(id)); shell.zoom.connect(func(by): world.rig.nudge(by, shell.free_area().get_center())); brain.acting.connect(_acting)
	if tool != "": add_child(load("res://tools/%s.gd" % tool).new())
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_MAXIMIZED)
		if not OS.has_feature("editor"): watch.begin(ProjectSettings.globalize_path("user://standstill.txt"))
		if "--returned" in OS.get_cmdline_user_args(): shell.toast("The app had stopped answering and was started again. Open Missions to continue your work.", true)

func _exit_tree() -> void: watch.end()

func _aliases() -> Dictionary:
	## Other spellings of the names, so a spoken name is recognised. Comes with the owner's own characters folder.
	var p := Simulation.cast_dir().path_join("aliases.json"); var d = JSON.parse_string(FileAccess.get_file_as_string(p)) if FileAccess.file_exists(p) else null; var o := {}
	if d is Dictionary: for k in d: if sim.by_slot.has(k) and d[k] is Array: o[k] = d[k]
	return o

func _forget_tests() -> void:
	var p := ProjectSettings.globalize_path("user://test")
	if DirAccess.dir_exists_absolute(p): OS.move_to_trash(p)

func pick(slot: String) -> void:
	shell.show_agent(slot)
	if slot == "": world.rig.follow = null; world.rig.shot("house")
	else: world.rig.track(sim.by_slot[slot])

func click(q: Vector2) -> void:
	## Agent first. A room seen from afar, or a neighbouring room, is fitted to the view. Inside a room, objects respond.
	var who := world.agent_at(q)
	if who != "": pick(who); return
	var id := world.rig.room_at(world.rig.to_art(q)); var here := world.rig.room_id; var s := world.spot_at(q)
	if id == "": world.rig.shot("house")
	elif world.rig.overview() or (here != "" and here != id): world.rig.shot(id)
	elif not s.is_empty() and shell.panel.slot != "": send(s)
	elif here == "": world.rig.shot(id)

func send(s: Dictionary) -> void:
	## Clicking an object sends the agent you are talking to there. Work always comes first.
	var a: Agent = sim.by_slot[shell.panel.slot]; var n: String = a.info.display_name
	if a.mode == "mission": shell.toast("%s is working and will not be interrupted." % n); return
	if s == a.place: return
	if s.taken != "": shell.toast("%s is in use." % s.title); return
	if s.owner not in ["", a.slot_name] or not Agent.LEISURE.has(s.kind): shell.toast("%s is reserved." % s.title); return
	a.go(s, a._arrive(s, 24.0))

func _acting(slot: String, on: bool) -> void:
	## While an agent works on the real desktop, they are there too, with a stop button.
	if on and companion == null and shell.prefs.companion: _appear(slot)
	elif on and companion: companion.resting = false
	elif not on and companion: companion.rest()
func _appear(slot: String) -> void:
	companion = Companion.new(); add_child(companion); companion.open(sim.by_slot[slot], world.rig.residents.get(slot), shell); companion.leave.connect(func(): companion.queue_free(); companion = null)

func _process(_d: float) -> void:
	Watch.beat += 1
	if Watch.beat % 60 == 0: Watch.doing = ", ".join(brain.busy.keys() + ([] if not live.on else ["live voice"]) + ([] if voice.mode == "off" else [voice.mode]))
	# Minimised: stop drawing, keep the organisation running.
	var h := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_MINIMIZED
	if h != hidden: hidden = h; Engine.max_fps = 15 if h else 0; world.suspend(h)
	if shell.sim == null: return
	if companion == null and shell.prefs.stay: _appear("desktop"); companion.rest()
	var f := shell.free_area(); var z := get_viewport().get_visible_rect().size; world.rig.area = Rect2(f.position / z, (f.size - Vector2(0, shell.bottom())) / z); var home := shell.page == "home"
	var m := get_viewport().get_mouse_position(); var over := home and f.has_point(m) and get_viewport().gui_get_hovered_control() == null; var who := world.agent_at(m) if over else ""; world.hover(m, over)
	if over or shell._peeking == "" or get_viewport().gui_get_hovered_control() == null: shell.peek(who, null, m)

func _unhandled_input(e: InputEvent) -> void:
	if shell.page != "home": return
	if e is InputEventKey and e.pressed and e.keycode == KEY_HOME: pick("")
	if e is InputEventMouseMotion and e.button_mask & (MOUSE_BUTTON_MASK_RIGHT | MOUSE_BUTTON_MASK_MIDDLE): world.rig.pan(e.relative)
	if not (e is InputEventMouseButton and e.pressed): return
	if e.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]: world.rig.nudge(1 if e.button_index == MOUSE_BUTTON_WHEEL_UP else -1, e.position)
	if e.button_index == MOUSE_BUTTON_LEFT:
		var f := get_viewport().gui_get_focus_owner()
		if f: f.release_focus()
		click(e.position)
