class_name Game
extends Node3D
## Puts the pieces together: sound clock, world, view, player and screen.

const REPEAT_SECONDS := 0.12

var engine := AudioEngine.new()
var clock: WorldClock
var world: World
var session := Session.new()
var view := WorldView.new()
var player := Player.new()
var music := MusicPlayer.new()
var tool := BuildTool.new()
var hud := Hud.new()
var slot := 0

var _ground := ShaderMaterial.new()
var _repeat := 0.0
## TEMPORARY, until the scanner: which test rhythm each machine has.
var _rhythms := {}


func _ready() -> void:
	Controls.setup()
	engine.process_priority = -10
	add_child(engine)
	clock = WorldClock.new(engine.mix_rate, Tuning.value("clock", "bpm"), Tuning.value("clock", "beats_per_bar"), Tuning.value("clock", "steps_per_beat"))
	clock.anchor_frame = engine.frames_mixed()
	world = World.new(clock)
	world.rng.randomize()
	world.load_map()
	add_child(session)
	session.start_host(world)
	session.answered.connect(_on_answered)
	add_child(music)
	music.start(engine, world)
	_make_scenery()
	add_child(view)
	view.start(world)
	player.position = Tuning.map("player_start")
	add_child(player)
	tool.session = session
	tool.player = player
	add_child(tool)
	add_child(hud)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_report_sound_problems()


func _process(delta: float) -> void:
	_follow_sound_device()
	music.listen_from(player.camera.global_transform)
	# The world moves with the sound you hear, not with the frame rate.
	var now := clock.position_at_frame(engine.heard_frame())
	while now >= world.step + 1:
		world.tick()
	view.refresh(now, clampf(now - world.step, 0.0, 1.0))

	var looking_at := player.look_at_world()
	tool.active = slot == 1
	tool.refresh(looking_at)
	_hold_actions(delta, looking_at)
	var grid := 1.0 if tool.active and Input.is_action_pressed("snap") else 0.0
	_ground.set_shader_parameter("grid_strength", grid)
	hud.refresh(slot, tool, session.carried().size(), _prompt(looking_at), "%d FPS\n%d %s drawn\nBar %d\n%d sounds playing\n%d notes dropped" % [
		
		Engine.get_frames_per_second(), view.murmurs.multimesh.visible_instance_count, Tuning.creatures(), clock.bar_of_step(world.step) + 1,
		engine.mixer.get_active_voices(), music.dropped])


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseButton and event.pressed:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			if event.button_index == MOUSE_BUTTON_LEFT:
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		elif tool.active:
			match event.button_index:
				MOUSE_BUTTON_LEFT: tool.click()
				MOUSE_BUTTON_RIGHT: tool.cancel()
				MOUSE_BUTTON_WHEEL_UP: tool.choose(-1)
				MOUSE_BUTTON_WHEEL_DOWN: tool.choose(1)
		elif event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_change_note(1)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_change_note(-1)
	elif event.is_action_pressed("slot_1"):
		slot = 0
	elif event.is_action_pressed("slot_2"):
		slot = 1
	elif event.is_action_pressed("rotate") and tool.active:
		tool.rotate_ghost()
	elif event.is_action_pressed("remove") and tool.active:
		var id: int = player.look_at_world().get("id", 0)
		if id:
			session.request({"type": "remove", "id": id})
	elif event.is_action_pressed("test_rhythm") and not tool.active:
		_next_rhythm()
	elif event.is_action_pressed("reload_sounds"):
		music.bank.reload(engine.mix_rate)
		hud.say("Sounds reloaded")
		_report_sound_problems()
	elif event.is_action_pressed("help"):
		hud.toggle_help()
	elif event.is_action_pressed("stats"):
		hud.toggle_stats()
	elif event.is_action_pressed("debug_refill"):
		session.request({"type": "debug_set_nests", "count": Tuning.map("nests")[0].count})
		hud.say("Nests refilled (testing)")
	elif event.is_action_pressed("debug_empty"):
		session.request({"type": "debug_set_nests", "count": 0})
		hud.say("Nests emptied (testing)")


# TEMPORARY controls, until the scanner can edit machines properly.

func _machine_looked_at() -> Machine:
	return world.buildings.get(player.look_at_world().get("id", 0)) as Machine


func _change_note(change: int) -> void:
	var machine := _machine_looked_at()
	if machine:
		session.request({"type": "set_note", "id": machine.id, "note": posmod(machine.note + change, 12)})


func _next_rhythm() -> void:
	var machine := _machine_looked_at()
	if not machine:
		return
	var list: Array = Tuning.value("test_rhythms", "list")
	_rhythms[machine.id] = (_rhythms.get(machine.id, 0) + 1) % list.size()
	var rhythm: Dictionary = list[_rhythms[machine.id]]
	for i in 2:
		var text: String = rhythm.get("ab"[i], ".")
		var steps := PackedInt32Array()
		for k in machine.patterns[i].steps.size():
			steps.append(int(text[k % text.length()] == "x"))
		session.request({"type": "set_pattern", "id": machine.id, "pattern": i, "steps": steps, "bars": rhythm.get("bars", [4, 4])[i]})
	hud.say(rhythm.name)


func _report_sound_problems() -> void:
	if music.bank.problems:
		hud.say("Sound problem: " + music.bank.problems[0], 8.0)


## Plugging in headphones can change the sample rate. Carry on in the same place.
func _follow_sound_device() -> void:
	var rate := int(AudioServer.get_mix_rate())
	if rate != engine.mix_rate:
		var position := clock.position_at_frame(engine.frames_mixed())
		engine.set_mix_rate(rate)
		clock.rebase(position, engine.frames_mixed(), rate)
		music.bank.reload(rate)


## Holding the grab or put key repeats it.
func _hold_actions(delta: float, looking_at: Dictionary) -> void:
	_repeat -= delta
	for action: String in {"use": "grab", "put": "put"}:
		if not Input.is_action_pressed(action):
			continue
		if Input.is_action_just_pressed(action):
			_repeat = 0.0
		if _repeat <= 0.0 and looking_at.get("id", 0):
			_repeat = REPEAT_SECONDS
			session.request({"type": "grab" if action == "use" else "put", "id": looking_at.id})


func _prompt(looking_at: Dictionary) -> String:
	if tool.active and tool.problem:
		return tool.problem
	var id: int = looking_at.get("id", 0)
	var text := view.describe(id)
	if id and world.buildings.get(id) is Nest:
		text += "\nE  grab a %s" % Tuning.creatures(1)
	elif id and world.buildings.get(id) is Machine and not tool.active:
		text += "\nWheel  note      T  rhythm"
	elif id and tool.active:
		text += "\nX  remove"
	return text


func _on_answered(_command: Dictionary, result: Dictionary) -> void:
	if not result.ok:
		hud.say(result.error)


func _make_scenery() -> void:
	var sky_look := ProceduralSkyMaterial.new()
	sky_look.sky_top_color = Color(0.62, 0.78, 0.97)
	sky_look.sky_horizon_color = Color(1.0, 0.88, 0.86)
	sky_look.ground_horizon_color = Color(1.0, 0.88, 0.86)
	sky_look.ground_bottom_color = Color(0.85, 0.9, 0.8)
	sky_look.sun_angle_max = 0.0
	var environment := WorldEnvironment.new()
	environment.environment = Environment.new()
	environment.environment.background_mode = Environment.BG_SKY
	environment.environment.sky = Sky.new()
	environment.environment.sky.sky_material = sky_look
	environment.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.environment.ambient_light_color = Color(1.0, 0.97, 0.98)
	environment.environment.ambient_light_energy = 0.8
	add_child(environment)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, 35, 0)
	sun.light_energy = 0.6
	sun.shadow_enabled = true
	sun.shadow_opacity = 0.7
	sun.directional_shadow_max_distance = 60.0
	add_child(sun)

	_ground.shader = preload("res://game/ground.gdshader")
	_ground.set_shader_parameter("grid_size", Tuning.value("world", "grid"))
	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = WorldView.LAYER_SOLID
	var floor_shape := CollisionShape3D.new()
	floor_shape.shape = WorldBoundaryShape3D.new()
	floor_body.add_child(floor_shape)
	var plane := MeshInstance3D.new()
	plane.mesh = PlaneMesh.new()
	plane.mesh.size = Vector2.ONE * (Tuning.map("half_size") * 2.0 + 60.0)
	plane.material_override = _ground
	floor_body.add_child(plane)
	add_child(floor_body)
