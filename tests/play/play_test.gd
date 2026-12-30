extends Node
## Plays the game by itself with fake key presses and mouse clicks, and checks
## that the whole build loop works. Needs a window.
## Run: godot --path . res://tests/play/play_test.tscn -- [shots=FOLDER]

var game: Game
var failures := 0
var shots := ""


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("shots="):
			shots = arg.trim_prefix("shots=")
			DirAccess.make_dir_recursive_absolute(shots)
	game = load("res://game/game.tscn").instantiate()
	Engine.max_fps = 60
	add_child(game)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	await _frames(5)
	await _play()
	print("Play test: %d failed" % failures)
	game.engine.shut_down()
	await get_tree().create_timer(0.3).timeout
	get_tree().quit(1 if failures else 0)


func _play() -> void:
	var world := game.world
	var nest: int = world.buildings.keys()[0]

	_stand(Vector3(0, 0, 5), Vector3(0, 0.6, 0))
	await _frames(3)
	await _tap(KEY_E)
	check(game.session.carried().size() >= 1, "E grabs from the nest")
	await _shot("1_nest")

	_key(KEY_2, true)
	_key(KEY_2, false)
	_stand(Vector3(4, 0, 7), Vector3(0, 0, 2.6))
	await _frames(3)
	await _shot("2_ghost")
	await _click()
	var vacuum := _find("vacuum")
	check(vacuum != 0, "vacuum placed beside the nest")

	_choose(game, "bin")
	_stand(Vector3(5, 0, 8), Vector3(0, 0, 13))
	await _frames(3)
	await _click()
	var bin := _find("bin")
	check(bin != 0, "bin placed")

	_choose(game, "pipe")
	_stand(Vector3(5, 0, 8), world.buildings[bin].port_position(0))
	await _frames(3)
	await _click()
	_stand(Vector3(5, 0, 8), world.buildings[vacuum].port_position(0))
	await _frames(3)
	await _shot("3_pipe_ghost")
	await _click()
	check(world.pipes.size() == 1 and world.pipes.values()[0].from[0] == vacuum, "pipe clicked together, flowing out of the vacuum")

	_choose(game, "junction")
	_key(KEY_CTRL, true)
	_stand(Vector3(5, 0, 8), Vector3(8.7, 0, 13.2))
	await _frames(3)
	await _shot("4_grid")
	await _click()
	_key(KEY_CTRL, false)
	var junction := _find("junction")
	check(junction != 0 and world.buildings[junction].pos == Vector3(8, 0, 14), "Ctrl snaps to the grid")
	await _click()

	# Nothing to look at while it fills, so skip drawing.
	RenderingServer.render_loop_enabled = false
	await get_tree().create_timer(7.0).timeout
	RenderingServer.render_loop_enabled = true
	check(world.buildings[bin].store.size() > 20, "bin is filling: %d" % world.buildings[bin].store.size())
	_key(KEY_1, true)
	_key(KEY_1, false)
	_stand(Vector3(4.5, 0, 6.5), Vector3(0, 0.7, 6.5))
	await _frames(3)
	await _shot("5_flowing")
	_stand(Vector3(2.4, 0, 5.5), Vector3(0, 1, 6.5))
	await _frames(3)
	await _shot("6_close")

	_key(KEY_2, true)
	_key(KEY_2, false)
	var inside: int = world.pipes.values()[0].looks.size()
	var before := game.session.carried().size()
	_stand(Vector3(4, 0, 7), world.pipes.values()[0].path.position_at(2.5))
	await _frames(3)
	await _tap(KEY_X)
	check(world.pipes.is_empty(), "X removes the pipe")
	check(game.session.carried().size() >= before + inside - 5, "its Murmurs go to the player")
	check(world.buildings.has(nest), "nest still there")

	var start := game.player.position
	_key(KEY_W, true)
	await get_tree().create_timer(0.5).timeout
	_key(KEY_W, false)
	check(game.player.position.distance_to(start) > 1.0, "W walks")


func check(ok: bool, what: String) -> void:
	print(("ok      " if ok else "FAILED  ") + what)
	failures += int(not ok)


func _find(kind: String) -> int:
	for building: Building in game.world.buildings.values():
		if building.kind == kind:
			return building.id
	return 0


func _choose(on: Game, kind: String) -> void:
	on.tool.choose(on.tool.choices.find(kind) - on.tool.choice)


func _stand(at: Vector3, looking_at: Vector3) -> void:
	game.player.position = at
	game.player.velocity = Vector3.ZERO
	var way := looking_at - (at + Vector3.UP * 1.6)
	game.player.rotation.y = atan2(-way.x, -way.z)
	game.player.camera.rotation.x = atan2(way.y, Vector2(way.x, way.z).length())


func _key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)


func _tap(code: Key) -> void:
	_key(code, true)
	await _frames(2)
	_key(code, false)
	await _frames(1)


func _click() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		Input.parse_input_event(event)
		await _frames(2)


func _frames(count: int) -> void:
	for i in count:
		await get_tree().physics_frame
		await get_tree().process_frame


func _shot(shot_name: String) -> void:
	if shots:
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(shots.path_join(shot_name + ".png"))
