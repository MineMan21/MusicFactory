extends "res://tests/play/play_test.gd"
## Builds a small factory that plays a tune, and checks what comes out.

## Note above the lowest, and rhythm number, for each machine. The first is a bass.
const TUNE := [[0, 4], [0, 1], [3, 2], [7, 4], [10, 6]]


func _play() -> void:
	var world := game.world
	var nest: int = world.buildings.keys()[0]
	_request({"type": "place", "kind": "vacuum", "pos": Vector3(0, 0, 3), "yaw": 0.0})
	var vacuum := _find("vacuum")

	# The first machine by hand, the rest by request.
	_key(KEY_2, true)
	_key(KEY_2, false)
	_choose(game, "strings_bass")
	_key(KEY_CTRL, true)
	_stand(Vector3(4, 0, 16), Vector3(4, 0, 10))
	await _frames(3)
	await _shot("1_ghost")
	await _click()
	_key(KEY_CTRL, false)
	var ids: Array[int] = [_find("strings_bass")]
	check(ids[0] != 0, "machine placed by hand")
	for i in 4:
		_request({"type": "place", "kind": "strings_alto", "pos": Vector3(6 + i * 2, 0, 10), "yaw": 0.0})
		ids.append(world.buildings.keys()[-1])
	check(world.buildings[ids[0]].row.size() == 5, "five machines in a row")
	_request({"type": "place", "kind": "bin", "pos": Vector3(18, 0, 14), "yaw": 0.0})
	_request({"type": "connect", "from": [vacuum, 0], "to": [ids[0], 1]})
	_request({"type": "connect", "from": [ids[4], 2], "to": [_find("bin"), 0]})
	check(world.pipes.size() == 2, "one pipe in, one pipe out")

	# Set notes and rhythms the way a player does: point, wheel, T.
	_key(KEY_1, true)
	_key(KEY_1, false)
	for i in 5:
		_stand(Vector3(4 + i * 2, 0, 15), Vector3(4 + i * 2, 0.6, 11))
		await _frames(3)
		for k in TUNE[i][0]:
			await _wheel()
		for k in TUNE[i][1]:
			await _tap(KEY_T)
	check(range(5).all(func(i: int) -> bool: return world.buildings[ids[i]].note == TUNE[i][0]), "the wheel sets notes")
	check(world.buildings[ids[3]].demand.peak == 6, "T sets rhythms")

	var played := {}
	world.note_decided.connect(func(m: Machine, step: int, _midi: int, _length: int) -> void:
		played.get_or_add(m.id, []).append(step))
	RenderingServer.render_loop_enabled = false
	await get_tree().create_timer(13.0).timeout
	RenderingServer.render_loop_enabled = true
	check(played.size() == 5, "every machine plays")
	check(played[ids[1]].all(func(s: int) -> bool: return s % 4 == 0) and played[ids[2]].all(func(s: int) -> bool: return s % 4 == 2), "each on its own rhythm")
	check(game.music.dropped == 0 and game.engine.mixer.get_late_notes() == 0, "no late or dropped notes")
	check(game.engine.mixer.get_active_voices() > 0, "sound is coming out")
	check(world.buildings[_find("bin")].store.size() > 10, "colorful Murmurs reach the bin")

	_stand(Vector3(8, 0, 17), Vector3(8, 1.4, 10))
	await _frames(3)
	await _shot("2_row")
	_stand(Vector3(7, 0, 13.4), Vector3(6, 1.6, 10))
	for i in 4:
		await _until_note(world.buildings[ids[1]])
		await _shot("3_pluck_%d" % i)
	_stand(Vector3(12, 0, 4.5), Vector3(8, 1.2, 10))
	await _frames(3)
	await _shot("4_behind")

	# Starve the row, and it should say so.
	_request({"type": "debug_set_nests", "count": 0})
	_request({"type": "remove", "id": vacuum})
	for id in ids:
		world.buildings[id].store.clear()
		world.buildings[id].incoming.clear()
	await _frames(3)
	check(world.buildings[ids[1]].status(world).begins_with("Out of"), "a starved machine says so")
	_tap(KEY_P)
	await _frames(3)
	check(game.music.bank.problems.is_empty(), "sounds reload while playing")
	check(world.buildings.has(nest), "nest still there")


func _request(command: Dictionary) -> void:
	game.session.request(command)


func _wheel() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_WHEEL_UP
	event.pressed = true
	Input.parse_input_event(event)
	await _frames(1)


## Waits until just after a machine's string is hit.
func _until_note(machine: Machine) -> void:
	var before := machine.last_hit
	while machine.last_hit == before:
		await get_tree().process_frame
