extends "res://tests/play/play_test.gd"
## Builds a small factory that plays a tune, and checks what comes out.

## Note above the lowest, and rhythm, for each machine. The first is a bass.
const TUNE := [[0, "x..x..x."], [0, "x..."], [3, "..x."], [7, "x..x..x."], [10, "....x..."]]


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
	world.buildings[_find("bin")].buffer = 5000
	check(world.pipes.size() == 2, "one pipe in, one pipe out")

	# Edit with the scanner the way a player does: point, hold Q, click.
	_key(KEY_1, true)
	_key(KEY_1, false)
	for i in 5:
		_stand(Vector3(4 + i * 2, 0, 15), Vector3(4 + i * 2, 0.6, 11))
		await _frames(3)
		if i == 0:
			check(game.hud.scanner.visible and game.editing == 0, "looking shows the panel with no button")
		_key(KEY_Q, true)
		await _frames(3)
		check(game.editing == ids[i] and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE, "holding Q edits machine %d" % i)
		var row := game.hud.scanner.rows[0]
		await _click_on(row.notes, row.notes.key_rect(TUNE[i][0]))
		for step in 64:
			if TUNE[i][1][step % 8 % TUNE[i][1].length()] == "x":
				await _click_on(row.steps, row.steps.step_rect(step))
		if i == 3:
			await _frames(3)
			await _shot("5_editing")
		_key(KEY_Q, false)
		await _frames(2)
		check(game.editing == 0 and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED, "letting go gives control back")
	check(range(5).all(func(i: int) -> bool: return world.buildings[ids[i]].note == TUNE[i][0]), "notes set by clicking keys")
	check(world.buildings[ids[3]].demand.peak == 6 and world.buildings[ids[1]].demand.peak == 4, "steps set by clicking")
	await _check_sequencer(ids)
	await _check_inventory()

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
	check(["scanner", "build_tool", "greys", "colorfuls"].all(func(id: String) -> bool: return UiStyle.icon(id) != null), "every item has an icon")
	check(world.buildings[ids[1]].status(world).begins_with("Out of"), "a starved machine says so")
	_tap(KEY_P)
	await _frames(3)
	check(game.music.bank.problems.is_empty(), "sounds reload while playing")
	check(world.buildings.has(nest), "nest still there")


func _check_sequencer(ids: Array[int]) -> void:
	var machine: Machine = game.world.buildings[ids[4]]
	var kept := machine.patterns[0].steps.duplicate()
	_key(KEY_Q, true)
	await _frames(3)
	var row := game.hud.scanner.rows[0]
	await _click_on(row.pattern_button, Rect2(Vector2.ZERO, row.pattern_button.size))
	check(row.viewing == 1 and row.steps.steps.count(0) == 64, "the A button flips to an empty B")
	check(Pattern.cycle_bars(machine.patterns) == 4, "looking at an empty B changes nothing")
	# Drag across a bar, then erase one step.
	await _drag(row.steps, row.steps.step_rect(0).get_center(), row.steps.step_rect(7).get_center(), MOUSE_BUTTON_LEFT)
	await _drag(row.steps, row.steps.step_rect(3).get_center(), row.steps.step_rect(3).get_center(), MOUSE_BUTTON_RIGHT)
	check(machine.patterns[1].steps.count(1) == 7 and machine.patterns[1].steps[3] == 0, "dragging adds, right-click erases")
	var more: Control = row.bar_count.get_child(3)
	await _click_on(more, Rect2(Vector2.ZERO, more.size))
	check(machine.patterns[1].bars == 5 and machine.patterns[0].bars == 4, "Change in Bars belongs to the pattern on screen")
	await _shot("6_pattern_b")
	await _click_on(row.pattern_button, Rect2(Vector2.ZERO, row.pattern_button.size))
	check(row.viewing == 0 and machine.patterns[0].steps == kept, "A is kept")
	_key(KEY_Q, false)
	await _frames(2)
	await _tap(KEY_C)
	_request({"type": "place", "kind": "strings_alto", "pos": Vector3(12, 0, 18), "yaw": 0.0})
	var copy: Machine = game.world.buildings.values()[-1]
	_stand(Vector3(12, 0, 23), Vector3(12, 0.6, 19))
	await _frames(3)
	await _tap(KEY_V)
	check(copy.note == machine.note and copy.patterns[1].steps == machine.patterns[1].steps and copy.patterns[1].bars == 5, "C and V copy a machine's settings")
	_request({"type": "remove", "id": copy.id})


func _check_inventory() -> void:
	_request({"type": "grab", "id": game.world.buildings.keys()[0]})
	_key(KEY_TAB, true)
	await _frames(3)
	var panel := game.hud.inventory
	var slots := game.session.inventory().slots
	check(panel.visible and game.player.busy, "holding Tab opens the inventory")
	await _drag(self, panel.slots[1].get_global_rect().get_center(), panel.slots[4].get_global_rect().get_center(), MOUSE_BUTTON_LEFT)
	check(slots[4] == "build_tool" and slots[1] == "", "dragging moves an item")
	await _shot("7_inventory")
	await _click_on(panel.slots[4], Rect2(Vector2.ZERO, panel.slots[4].size))
	await _click_on(panel.slots[1], Rect2(Vector2.ZERO, panel.slots[1].size))
	check(slots[1] == "build_tool", "clicking twice moves it back")
	_key(KEY_TAB, false)
	await _frames(2)
	check(not panel.visible and not game.player.busy, "letting go closes it")
	_key(KEY_3, true)
	_key(KEY_3, false)
	await _frames(2)
	check(game.held_id() == "" and not game.tool.active, "an empty slot is bare hands")


func _click_on(control: Control, rect: Rect2) -> void:
	var at := control.get_global_transform_with_canvas() * rect.get_center()
	await _drag(self, at, at, MOUSE_BUTTON_LEFT)


## Moves in screen positions, or inside a control if one is given.
func _drag(on: Node, from: Vector2, to: Vector2, button: MouseButton) -> void:
	if on is Control:
		from = on.get_global_transform_with_canvas() * from
		to = on.get_global_transform_with_canvas() * to
	_mouse_move(from)
	_mouse_button(from, button, true)
	if from != to:
		_mouse_move(to)
	_mouse_button(to, button, false)
	await get_tree().process_frame


func _mouse_move(at: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = at
	event.global_position = at
	get_viewport().push_input(event, true)


func _mouse_button(at: Vector2, button: MouseButton, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.position = at
	event.global_position = at
	event.button_index = button
	event.button_mask = (1 << (button - 1)) if pressed else 0
	event.pressed = pressed
	get_viewport().push_input(event, true)


func _request(command: Dictionary) -> void:
	game.session.request(command)


## Waits until just after a machine's string is hit.
func _until_note(machine: Machine) -> void:
	var before := machine.last_hit
	while machine.last_hit == before:
		await get_tree().process_frame
