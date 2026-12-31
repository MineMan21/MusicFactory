extends "res://tests/play/play_test.gd"
## Fills the vat, watches the whole show, and checks it stays on the beat.


func _play() -> void:
	var world := game.world
	_key(KEY_2, true)
	_key(KEY_2, false)
	_choose(game, "vat")
	_key(KEY_CTRL, true)
	_stand(Vector3(14, 0, 14), Vector3(14, 0, 4))
	await _frames(3)
	await _shot("1_ghost")
	await _click()
	_key(KEY_CTRL, false)
	var vat := world.vat()
	check(vat != null, "vat placed by hand")
	_key(KEY_3, true)
	_key(KEY_3, false)
	await _frames(2)
	await _shot("2_empty")
	# A row of machines playing into it.
	game.session.request({"type": "place", "kind": "junction", "pos": Vector3(vat.pos.x, 0, vat.pos.z + 8), "yaw": 0.0})
	var junction := _find("junction")
	game.session.request({"type": "connect", "from": [junction, 2], "to": [vat.id, 3]})
	check(world.pipes.size() == 1, "pipe into the vat")
	for i in 90:
		vat.accept(world, world.random_color())
	world.buildings[junction].store.append_array(range(30).map(func(_i: int) -> int: return world.random_color()))
	await get_tree().create_timer(2.5).timeout
	_stand(Vector3(7.5, 0, 9), Vector3(14, 3, 4))
	await _frames(3)
	await _shot("3_party")
	check(vat.store.size() > 95, "arrivals join through the pipe")

	_key(KEY_1, true)
	_key(KEY_1, false)
	await _frames(2)
	check(not game.held_item._rattle.playing, "quiet scanner")
	_stand(Vector3(14, 0, 14), Vector3(14, 30, 4))
	await _tap(KEY_Q)
	check(game.held_item._rattle.playing, "Q rattles even when pointing at nothing")
	_stand(Vector3(7.5, 0, 9), Vector3(14, 3.8, 4))
	await _tap(KEY_O)
	for i in 10:
		vat.accept(world, world.random_color())
	while not vat.showing:
		await get_tree().process_frame
	for moment: Array in [[8.0, "4_roll"], [15.75, "5_press"], [18.0, "6_splash"], [24.0, "7_sauce"], [34.0, "8_bottle"], [41.0, "9_countdown"], [52.0, "10_launch"], [66.0, "11_new_goal"]]:
		RenderingServer.render_loop_enabled = false
		while world.clock.position_at_frame(game.engine.heard_frame()) < vat.show_start + moment[0] - 1.0:
			await get_tree().process_frame
		RenderingServer.render_loop_enabled = true
		while world.clock.position_at_frame(game.engine.heard_frame()) < vat.show_start + moment[0]:
			await get_tree().process_frame
		await _shot(moment[1])
	check(world.bottles == 1 and world.goal() == 500, "shipped, and the goal went up")
	check(game.music.dropped == 0 and game.engine.mixer.get_late_notes() == 0, "every sound was on time")
	check(game.music.bank.problems.is_empty(), "all sounds load")
