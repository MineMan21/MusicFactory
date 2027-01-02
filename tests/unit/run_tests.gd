extends SceneTree
## Fast automated tests with no sound device needed.
## Run: godot --headless --path . -s res://tests/unit/run_tests.gd

var checks := 0
var failures := 0


func _initialize() -> void:
	for method in get_method_list():
		if method.name.begins_with("test_"):
			call(method.name)
	print("%d checks, %d failed" % [checks, failures])
	quit(1 if failures else 0)


func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAILED: ", what)


func test_clock_steps_round_trip() -> void:
	for rate: int in [44100, 48000]:
		for bpm: float in [120.0, 97.3, 174.0]:
			var clock := WorldClock.new(rate, bpm)
			clock.anchor_frame = 12345
			var ok := true
			for step in range(-40, 5000, 7):
				var frame := clock.frame_at_step(step)
				ok = ok and clock.step_at_frame(frame) == step and clock.step_at_frame(frame - 1) == step - 1
			check(ok, "steps round trip at %d Hz, %s BPM" % [rate, bpm])


func test_clock_does_not_drift() -> void:
	var clock := WorldClock.new(44100, 120.0)
	# A day of music: 120 BPM is exactly 8 steps a second.
	check(clock.frame_at_step(8 * 86400) == 44100 * 86400, "no drift after 24 hours")


func test_clock_bars() -> void:
	var clock := WorldClock.new(48000)
	check(clock.bar_of_step(15) == 0 and clock.bar_of_step(16) == 1 and clock.bar_of_step(-1) == -1, "bar of step")
	check(clock.next_bar_step(0) == 16 and clock.next_bar_step(15) == 16 and clock.next_bar_step(16) == 32, "next bar")


func test_scheduler_uneven_frames() -> void:
	var clock := WorldClock.new(44100)
	var scheduler := NoteScheduler.new(clock, 0.5)
	var seen: Array[int] = []
	var early := [true]
	var now := [0]
	scheduler.step_due.connect(func(step: int, frame: int) -> void:
		seen.append(step)
		early[0] = early[0] and frame >= now[0] and frame == clock.frame_at_step(step))
	var rng := RandomNumberGenerator.new()
	rng.seed = 2
	for i in 200:
		scheduler.update(now[0])
		now[0] += rng.randi_range(100, 21000)
	check(seen == Array(range(seen.size()), TYPE_INT, "", null) and seen.size() > 100, "each step announced once, in order")
	check(early[0] and scheduler.missed_steps == 0, "always in time when freezes are under the lookahead")
	var count := seen.size()
	now[0] += 44100 * 3
	scheduler.update(now[0])
	check(scheduler.missed_steps > 0 and seen.size() - count <= 5, "long freeze skips steps without a burst")


func _mix(playback: AudioStreamPlayback, frames: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	while out.size() < frames:
		out.append_array(playback.mix_audio(1.0, 512))
	return out


func test_mixer_is_frame_exact() -> void:
	var mixer := NoteMixer.new()
	var playback := mixer.instantiate_playback()
	playback.start()
	var click := mixer.add_sample(PackedVector2Array([Vector2(1, 0.5), Vector2(0.25, 0.25)]))
	var starts := [0, 1, 511, 512, 700, 1023, 1536, 5000]
	for start: int in starts:
		mixer.schedule(click, start, 1.0, 0.5)
	var expected := PackedVector2Array()
	expected.resize(5120)
	for start: int in starts:
		expected[start] += Vector2(1, 0.25)
		expected[start + 1] += Vector2(0.25, 0.125)
	check(_mix(playback, 5120) == expected, "notes land on the exact frame, across chunk edges")
	check(mixer.get_late_notes() == 0 and mixer.get_active_voices() == 0, "no late or stuck notes")
	mixer.schedule(click, 10)
	check(_mix(playback, 512)[0].x == 1.0 and mixer.get_late_notes() == 1, "late note plays at once and is counted")


func test_mixer_clear_remove_and_overload() -> void:
	var mixer := NoteMixer.new()
	var playback := mixer.instantiate_playback()
	playback.start()
	var tone := PackedVector2Array()
	tone.resize(88200)
	tone.fill(Vector2(0.001, 0.001))
	var id := mixer.add_sample(tone)
	mixer.schedule(id, 600)
	mixer.clear_notes()
	check(_mix(playback, 1024).count(Vector2.ZERO) == 1024, "clear removes waiting notes")
	mixer.schedule(id, 1024)
	mixer.remove_sample(id)
	check(_mix(playback, 512)[0].x > 0.0, "a removed sample still finishes its notes")
	id = mixer.add_sample(tone)
	var accepted := 0
	for i in 9000:
		accepted += int(mixer.schedule(id, 2000))
	check(accepted == 8192, "a full queue refuses notes instead of crashing")
	_mix(playback, 1024)
	check(mixer.get_active_voices() == 1024, "voices are capped")
	var begin := Time.get_ticks_usec()
	_mix(playback, 44100)
	var load_percent := (Time.get_ticks_usec() - begin) / 10000.0
	print("Mixing 1024 notes at once uses %.1f%% of one CPU core" % load_percent)
	check(load_percent < 50.0, "mixer keeps up with 1024 notes")


func test_soundfont() -> void:
	var font := SoundFont.new()
	check(font.load_file("res://missing.sf2") != OK, "missing soundfont reports an error")
	check(font.load_file("res://project.godot") != OK, "broken soundfont reports an error")
	check(font.load_file("res://assets/sounds/placeholder.sf2") == OK, "placeholder soundfont loads")
	check(font.get_presets().map(func(p: Dictionary) -> int: return p.preset) == [45, 46, 56], "presets listed")
	check(font.render_note(0, 99, 60, 0.1, 1.0, 44100).is_empty(), "missing preset gives nothing")
	var one := font.render_note(0, 46, 69, 0.125, 2.0, 44100)
	check(one.size() > 4410 and one == font.render_note(0, 46, 69, 0.125, 2.0, 44100), "rendering is repeatable")
	# A trumpet held for 6 s is far longer than its recording, so this needs the loop.
	var held := font.render_note(0, 56, 69, 6.0, 7.0, 44100)
	var loud := 0.0
	for i in range(5 * 44100, 5 * 44100 + 2000):
		loud = maxf(loud, absf(held[i].x))
	check(loud > 0.02, "held notes sustain")
	check(absf(held[held.size() - 1].x) < 0.01, "notes end quietly")


func _world() -> World:
	var world := World.new(WorldClock.new(44100))
	world.load_map()
	world.add_player(1)
	return world


func _put_building(world: World, kind: String, pos: Vector3, yaw := 0.0) -> int:
	var result := world.apply(1, {"type": "place", "kind": kind, "pos": pos, "yaw": yaw})
	check(result.ok, "place %s: %s" % [kind, result.error])
	return result.id


func _pipe(world: World, from: int, from_port: int, to: int, to_port: int) -> int:
	var result := world.apply(1, {"type": "connect", "from": [from, from_port], "to": [to, to_port]})
	check(result.ok, "connect: " + result.error)
	return result.id


func _count_all(world: World) -> int:
	var total := world.squished
	for building: Building in world.buildings.values():
		total += building.contents().size()
		if building is Nest:
			total += building.count + building.hand_only
	for pipe: Pipe in world.pipes.values():
		total += pipe.size()
	for looks: Array in world.carried.values():
		total += looks.size()
	return total


func _run(world: World, bars: int) -> void:
	for i in bars * 16:
		world.tick()


func test_placement_rules() -> void:
	var world := _world()
	var place := func(kind: String, pos: Vector3, yaw := 0.0) -> bool:
		return world.placement_error(kind, pos, yaw).is_empty()
	check(not place.call("vacuum", Vector3(20, 0, 0)), "vacuum needs a nest")
	check(place.call("vacuum", Vector3(0, 0, 3)), "vacuum beside a nest")
	check(not place.call("vacuum", Vector3(0, 0, 2)), "no overlapping")
	check(not place.call("nest", Vector3(20, 0, 0)), "nests can't be built")
	_put_building(world, "bin", Vector3(10, 0, 10))
	check(place.call("bin", Vector3(12, 0, 10)), "side by side is fine")
	check(not place.call("bin", Vector3(12, 0, 10), PI / 4), "turned corners collide")
	check(not world.apply(9, {"type": "grab", "id": 1}).ok, "unknown player refused")
	check(not world.apply(1, {"type": "nonsense"}).ok, "unknown action refused")


func test_pipe_rules() -> void:
	var world := _world()
	var vacuum := _put_building(world, "vacuum", Vector3(0, 0, 3))
	var bin := _put_building(world, "bin", Vector3(0, 0, 12))
	var other := _put_building(world, "bin", Vector3(6, 0, 12))
	check(world.plan_pipe([bin, 0], [other, 0]).error != "", "entrance to entrance refused")
	check(world.plan_pipe([vacuum, 0], [vacuum, 0]).error != "", "pipe to itself refused")
	check(world.plan_pipe([vacuum, 7], [bin, 0]).error != "", "bad port refused")
	var pipe := _pipe(world, bin, 0, vacuum, 0)
	check(world.pipes[pipe].from[0] == vacuum, "pipes flow the right way whichever end is clicked first")
	check(world.plan_pipe([vacuum, 0], [other, 0]).error != "", "one pipe per port")


func test_pipe_capacity_and_backing_up() -> void:
	var world := _world()
	var a := _put_building(world, "junction", Vector3(10, 0, 0))
	var b := _put_building(world, "bin", Vector3(10, 0, 20))
	var pipe: Pipe = world.pipes[_pipe(world, a, 0, b, 0)]
	world.buildings[b].buffer = 200
	var top := 0
	var ordered := true
	for i in 16 * 40:
		while world.buildings[a].store.size() < 8:
			world.buildings[a].store.append(0)
		var before := pipe.queue.get_places()
		var left := pipe.queue.get_taken()
		world.tick()
		left = pipe.queue.get_taken() - left
		top = maxi(top, pipe.meter.per_bar())
		var places := pipe.queue.get_places()
		for k in places.size():
			ordered = ordered and (k == 0 or places[k - 1] - places[k] >= pipe.spacing - 0.001)
			ordered = ordered and (k + left >= before.size() or places[k] >= before[k + left] - 0.001)
	check(top == 40, "a full pipe carries its capacity of 40 per bar, got %d" % top)
	check(ordered, "nobody overlaps or goes backwards")
	check(world.buildings[b].store.size() == 200 and pipe.is_backed_up(), "a full end backs the pipe up")
	var most := int(pipe.path.length / pipe.spacing) + 1
	check(pipe.size() <= most and pipe.size() >= most - 1, "the pipe is packed, not overfilled")


func test_junction_splits_and_joins_evenly() -> void:
	var world := _world()
	var source := _put_building(world, "vacuum", Vector3(0, 0, 3))
	var split := _put_building(world, "junction", Vector3(0, 0, 8))
	var left := _put_building(world, "bin", Vector3(-6, 0, 14))
	var right := _put_building(world, "bin", Vector3(6, 0, 14))
	_pipe(world, source, 0, split, 2)
	_pipe(world, split, 3, left, 0)
	_pipe(world, split, 1, right, 0)
	_run(world, 14)
	var l: int = world.buildings[left].store.size()
	var r: int = world.buildings[right].store.size()
	check(l > 100 and absi(l - r) <= 3, "split evenly: %d and %d" % [l, r])
	var vacuum: Vacuum = world.buildings[source]
	check(vacuum.imports.per_bar() == 32 and vacuum.exports.per_bar() == 32, "vacuum runs at its rate")

	world = _world()
	var a := _put_building(world, "junction", Vector3(10, 0, 0))
	var b := _put_building(world, "junction", Vector3(20, 0, 0))
	var join := _put_building(world, "junction", Vector3(15, 0, 8))
	var end := _put_building(world, "bin", Vector3(15, 0, 16))
	var from_a: Pipe = world.pipes[_pipe(world, a, 0, join, 3)]
	var from_b: Pipe = world.pipes[_pipe(world, b, 0, join, 1)]
	_pipe(world, join, 0, end, 0)
	for i in 16 * 7:
		for id: int in [a, b]:
			while world.buildings[id].store.size() < 8:
				world.buildings[id].store.append(0)
		world.tick()
	check(absi(from_a.meter.per_bar() - from_b.meter.per_bar()) <= 1 and from_a.meter.per_bar() >= 19,
		"joined pipes share fairly: %d and %d" % [from_a.meter.per_bar(), from_b.meter.per_bar()])


func test_no_murmurs_lost_or_duplicated() -> void:
	var world := _world()
	var random := RandomNumberGenerator.new()
	random.seed = 5
	var total := _count_all(world)
	var ok := true
	var placed := 0
	for i in 3000:
		var ids: Array = world.buildings.keys() + world.pipes.keys()
		var id: int = ids[random.randi() % ids.size()]
		var spot := Vector3(random.randf_range(-12, 12), 0, random.randf_range(-12, 12))
		var command: Dictionary = [
			{"type": "place", "kind": ["vacuum", "junction", "vat", "strings_alto", "bin"][random.randi() % 5], "pos": spot, "yaw": random.randf() * TAU},
			{"type": "connect", "from": [id, random.randi() % 4], "to": [ids[random.randi() % ids.size()], random.randi() % 4]},
			{"type": "place", "kind": "strings_bass", "pos": spot.snappedf(2.0), "yaw": 0.0},
			{"type": "set_pattern", "id": id, "pattern": 0, "steps": _steps("x."), "bars": 4},
			{"type": "connect", "from": [id, 0], "to": [ids[random.randi() % ids.size()], 0]},
			{"type": "remove", "id": id if random.randf() < 0.2 else -1},
			{"type": "grab", "id": id},
			{"type": "put", "id": id},
		][random.randi() % 8]
		placed += int(world.apply(1, command).ok)
		world.tick()
		if _count_all(world) != total:
			ok = false
			break
	check(ok and placed > 300, "count never changes through %d random actions" % placed)


func test_nest_fallback() -> void:
	var world := _world()
	var nest: Nest = world.buildings.values()[0]
	_run(world, 40)
	check(nest.hand_only == 0, "no respawn while the nest has some")
	for i in 3:
		world.apply(1, {"type": "grab", "id": nest.id})
	nest.count = 0
	_run(world, 40)
	check(nest.hand_only == 0, "no respawn while a player carries enough")
	world.carried[1] = [100, 100, 100]
	_run(world, 4)
	check(nest.hand_only == 1, "comes back slowly, and colorful ones don't count")
	_put_building(world, "vacuum", Vector3(0, 0, 3))
	_run(world, 40)
	check(nest.hand_only == 4 and nest.count == 0, "stops at 4, and vacuums leave them alone")
	world.carried[1].clear()
	for i in 2:
		world.apply(1, {"type": "grab", "id": nest.id})
	_run(world, 40)
	check(world.carried[1].size() == 2 and nest.hand_only == 2, "stops once the player has enough")


func _steps(text: String) -> PackedInt32Array:
	var steps := PackedInt32Array()
	for i in int(Tuning.value("sequence", "bars")) * 16:
		steps.append(int(text[i % text.length()] == "x"))
	return steps


func _machine(world: World, pos: Vector3, rhythm: String, kind := "strings_alto") -> Machine:
	var id := _put_building(world, kind, pos)
	check(world.apply(1, {"type": "set_pattern", "id": id, "pattern": 0, "steps": _steps(rhythm), "bars": 4}).ok, "set pattern")
	return world.buildings[id]


func test_pattern_switching() -> void:
	var a := Pattern.new(64, 8)
	var b := Pattern.new(64, 4)
	var both: Array[Pattern] = [a, b]
	check(Pattern.cycle_bars(both) == 8 and Pattern.locate(both, 8 * 16, 16).pattern == 0, "an empty B is left out")
	b.play_when_empty = true
	check(Pattern.cycle_bars(both) == 12, "unless it's a deliberate rest")
	b.play_when_empty = false
	b.steps[0] = 1
	var ok := true
	for bar in range(0, 60):
		var at := Pattern.locate(both, bar * 16 + 5, 16)
		var turn := bar % 12
		ok = ok and at.pattern == (0 if turn < 8 else 1)
		ok = ok and at.step == ((turn if turn < 8 else turn - 8) % 4) * 16 + 5
	check(ok, "A for 8 bars, B for 4, always starting from the first step")
	a.bars = 2
	check(Pattern.locate(both, 16 + 3, 16).step == 19 and Pattern.locate(both, 32, 16) == {"pattern": 1, "step": 0}, "A at 2 bars plays its first half")
	a.steps = _steps("x...")
	b.steps = _steps("x.")
	a.bars = 4
	check(Pattern.demand(both, 16) == {"average": 6.0, "peak": 8}, "demand shows average and peak")


func _heard(world: World) -> Array:
	var heard := []
	world.note_decided.connect(func(m: Machine, step: int, midi: int, _length: int) -> void: heard.append([m.id, step, midi]))
	return heard


func test_machines_play_on_the_beat() -> void:
	var world := _world()
	var heard := _heard(world)
	var early := _machine(world, Vector3(10, 0, 0), "x...")
	var bin := _put_building(world, "bin", Vector3(20, 0, 8))
	_pipe(world, early.id, 2, bin, 0)
	early.store.assign(range(32).map(func(_i: int) -> int: return 0))
	_run(world, 3)
	for i in 7:
		world.tick()
	var late := _machine(world, Vector3(10, 0, 20), "x...")
	late.store.assign(early.store)
	_run(world, 2)
	check(heard.all(func(n: Array) -> bool: return n[1] % 4 == 0 and n[2] == 57), "notes fall on the beat, on A3")
	var by := func(id: int) -> Array:
		return heard.filter(func(n: Array) -> bool: return n[0] == id and n[1] >= 64).map(func(n: Array) -> int: return n[1])
	check(by.call(early.id) == by.call(late.id) and by.call(late.id).size() > 3, "machines built at different times line up")
	check(world.buildings[bin].store.size() > 5 and world.buildings[bin].store.all(func(l: int) -> bool: return not world.is_grey(l)), "used ones leave, all colorful")
	check(heard.all(func(n: Array) -> bool: return n[1] >= 16), "a new machine starts on a bar")

	heard.clear()
	while world.step % 16 != 2:
		world.tick()
	world.apply(1, {"type": "set_note", "id": early.id, "note": 3})
	var from := world.step + 4
	_run(world, 2)
	var own := heard.filter(func(n: Array) -> bool: return n[0] == early.id)
	var bar_after := (from / 16 + 1) * 16
	check(own.all(func(n: Array) -> bool: return n[2] == (60 if n[1] >= bar_after else 57)) and own.size() > 6, "a note change waits for the next bar")


func test_starving_skips_notes_but_keeps_rhythm() -> void:
	var world := _world()
	var heard := _heard(world)
	var machine := _machine(world, Vector3(10, 0, 0), "x.")
	var bin := _put_building(world, "bin", Vector3(20, 0, 8))
	_pipe(world, machine.id, 2, bin, 0)
	_run(world, 2)
	for i in 100:
		if i % 7 == 0:
			machine.store.append(0)
		world.tick()
	check(heard.size() > 10 and heard.all(func(n: Array) -> bool: return n[1] % 2 == 0), "%d notes still on the beat" % heard.size())
	check(machine.last_skipped > machine.last_played - 16 and machine.status(world) != "", "starving is shown")


func test_blocked_exit_stops_the_machine() -> void:
	var world := _world()
	var heard := _heard(world)
	var machine := _machine(world, Vector3(10, 0, 0), "x.")
	machine.store.assign(range(32).map(func(_i: int) -> int: return 0))
	_run(world, 8)
	var stopped := heard.size()
	check(stopped >= 8 and stopped < 14 and machine.store.size() == 32 - stopped, "stops with a full exit after %d notes" % stopped)
	check(machine.status(world) == "Needs an exit pipe", "and says why")
	var bin := _put_building(world, "bin", Vector3(20, 0, 8))
	_pipe(world, machine.id, 2, bin, 0)
	_run(world, 2)
	check(heard.size() > stopped + 6 and world.buildings[bin].store.size() > 8, "starts again once it clears")


func test_rows_share_supply_and_exit() -> void:
	var world := _world()
	var heard := _heard(world)
	var row: Array[Machine] = []
	for i in 5:
		row.append(_machine(world, Vector3(8 + i * 2, 0, 10), "x...", "strings_bass" if i == 0 else "strings_alto"))
	var alone := _machine(world, Vector3(8, 0, 20.5), "x...")
	check(row[4].row.size() == 5 and alone.row.size() == 1, "side by side machines link, others don't")
	check(world.is_port_covered(row[1], 0) and not world.is_port_covered(row[0], 1), "only the ends take pipes")
	check(world.plan_pipe([row[1].id, 2], [alone.id, 0]).error != "", "no pipes in the middle of a row")
	var vacuum := _put_building(world, "vacuum", Vector3(0, 0, 3))
	var bin := _put_building(world, "bin", Vector3(24, 0, 20))
	_pipe(world, vacuum, 0, row[0].id, 1)
	_pipe(world, row[4].id, 2, bin, 0)
	check(world.placement_error("strings_alto", Vector3(18, 0, 10), 0.0) == "A pipe is in the way", "can't extend over a pipe")
	_run(world, 12)
	heard.clear()
	_run(world, 4)
	for machine in row:
		var count := heard.filter(func(n: Array) -> bool: return n[0] == machine.id).size()
		check(count == 16, "machine %d plays every beat: %d" % [machine.id, count])
	check(world.buildings[bin].store.size() > 100, "one exit pipe serves the row")
	var total := _count_all(world)
	world.apply(1, {"type": "remove", "id": row[2].id})
	check(_count_all(world) == total and row[0].row.size() == 2 and row[4].row.size() == 2, "removing the middle splits the row and loses nobody")
	_run(world, 6)
	check(_count_all(world) == total, "still nobody lost")


func test_colorful_never_power_machines() -> void:
	var world := _world()
	var machine := _machine(world, Vector3(10, 0, 0), "x")
	world.carried[1] = [world.random_color()]
	check(not world.apply(1, {"type": "put", "id": machine.id}).ok, "colorful refused by hand")
	world.carried[1] = [0]
	check(world.apply(1, {"type": "put", "id": machine.id}).ok, "grey accepted by hand")


func test_clock_rebase() -> void:
	var clock := WorldClock.new(44100)
	clock.anchor_frame = 100
	clock.rebase(37.25, 90000, 48000)
	check(absf(clock.position_at_frame(90000) - 37.25) < 0.001 and clock.frame_at_step(45) - clock.frame_at_step(37) == 48000, "keeps its place when the sample rate changes")


func test_mixer_emitters_and_measuring() -> void:
	var mixer := NoteMixer.new()
	var playback := mixer.instantiate_playback()
	playback.start()
	var flat := PackedVector2Array()
	flat.resize(2048)
	flat.fill(Vector2(0.5, 0.5))
	var id := mixer.add_sample(flat)
	mixer.set_emitter(3, 1.0, 0.5)
	mixer.schedule(id, 0, 1.0, 1.0, 3)
	check(_mix(playback, 512)[511].is_equal_approx(Vector2(0.5, 0.25)), "emitter sets volume")
	mixer.set_emitter(3, 0.0, 0.5)
	var fading := _mix(playback, 512)
	check(fading[0].x > 0.49 and absf(fading[256].x - 0.25) < 0.01 and fading[511].x < 0.01, "volume glides without clicks")
	flat.resize(4410)
	flat.fill(Vector2(0.5, 0.5))
	check(NoteMixer.measure(flat, 44100).is_equal_approx(Vector2(0.5, 0.5)), "loudness and peak")


func test_note_names() -> void:
	check(NoteNames.of(60) == "C4" and NoteNames.of(69) == "A4" and NoteNames.of(33) == "A1", "middle C is C4")
	check(NoteNames.parse("c#4") == 61 and NoteNames.parse("A1") == 33 and NoteNames.parse("H2") == -1 and NoteNames.parse("") == -1, "names read back")


## Strongest pitch in a sound, by counting how well it repeats.
func _pitch(frames: PackedVector2Array, rate: int, near: float) -> float:
	var best := -INF
	var found := 0.0
	for lag in range(int(rate / near / 1.12), int(rate / near * 1.12) + 1):
		var sum := 0.0
		for i in range(2000, 5000):
			sum += frames[i].x * frames[i + lag].x
		if sum > best:
			best = sum
			found = float(rate) / lag
	return found


func _sound_folder(map: String) -> String:
	var folder := "user://sound_test/"
	DirAccess.make_dir_recursive_absolute(folder)
	var file := FileAccess.open(folder + "sound_map.cfg", FileAccess.WRITE)
	file.store_string(map)
	file.close()
	DirAccess.copy_absolute("res://assets/sounds/placeholder.sf2", folder + "good.sf2")
	DirAccess.copy_absolute("res://project.godot", folder + "broken.sf2")
	DirAccess.copy_absolute("res://project.godot", folder + "broken.wav")
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = 22050
	var data := PackedByteArray()
	data.resize(22050 * 2)
	for i in 22050:
		data.encode_s16(i * 2, roundi(9000 * sin(TAU * 220.0 * i / 22050)))
	wav.data = data
	wav.save_to_wav(folder + "a3.wav")
	return folder


func _note(bank: SoundBank, kind: String, midi: int) -> PackedVector2Array:
	return bank._render(kind, bank._note_files(kind, midi)[0], midi, 0.125)


func test_sound_map() -> void:
	var bank := SoundBank.new(NoteMixer.new())
	bank.reload(44100)
	check(bank.problems.is_empty(), "the game's own sound map works: %s" % [bank.problems])
	var tuned := true
	for midi: int in [57, 64, 68]:
		var hz := 440.0 * pow(2.0, (midi - 69) / 12.0)
		tuned = tuned and absf(_pitch(_note(bank, "strings_alto", midi), 44100, hz) / hz - 1.0) < 0.015
	check(tuned, "soundfont notes are in tune")

	var rate := int(AudioServer.get_mix_rate())
	bank = SoundBank.new(NoteMixer.new(), _sound_folder("[strings_alto]\nwavs={\"A3\": \"a3.wav\"}\n[strings_bass]\nsoundfont=\"good.sf2\"\npreset=46\nvolume=0.5"))
	bank.reload(rate)
	check(not bank.problems.any(func(p: String) -> bool: return "strings" in p), "swapping sounds needs only the map: %s" % [bank.problems])
	check(absf(_pitch(_note(bank, "strings_alto", 57), rate, 220.0) - 220.0) < 3.0, "a recording plays at its own pitch")
	check(absf(_pitch(_note(bank, "strings_alto", 64), rate, 329.6) - 329.6) < 5.0, "and is shifted for other notes")
	var alto: float = NoteMixer.measure(_note(bank, "strings_alto", 63), rate).x * bank.sample("strings_alto", 63, 0.125).gain
	var bass: float = NoteMixer.measure(_note(bank, "strings_bass", 39), rate).x * bank.sample("strings_bass", 39, 0.125).gain
	check(absf(alto / bass - 2.0) < 0.01, "loudness is evened out, then volume applies")

	for bad: Array in [
		["", "no sound"], ["[strings_alto", "typo"],
		["[strings_alto]\nsoundfont=\"gone.sf2\"", "isn't in the sounds folder"],
		["[strings_alto]\nsoundfont=\"broken.sf2\"", "can't be read"],
		["[strings_alto]\nwavs={\"A3\": \"broken.wav\"}", "can't be read"],
		["[strings_alto]\nwavs={\"H9\": \"a3.wav\"}", "isn't a note name"],
		["[strings_alto]\nwavs=5", "no usable wavs"],
		["[strings_alto]\nsoundfont=\"good.sf2\"\npreset=99", "no preset 99"],
	]:
		bank = SoundBank.new(NoteMixer.new(), _sound_folder(bad[0]))
		bank.reload(44100)
		check(bank.problems.any(func(p: String) -> bool: return bad[1] in p) and bank.sample("strings_alto", 57, 0.125).id >= 0, "plays a placeholder and explains: " + bad[1])


func test_inventory() -> void:
	var world := _world()
	var slots := world.inventories[1].slots
	check(slots[0] == "scanner" and slots[1] == "build_tool" and slots[2] == "", "starts with the scanner and build tool")
	var nest: int = world.buildings.keys()[0]
	world.apply(1, {"type": "grab", "id": nest})
	check(slots[9] == "greys", "Murmurs appear as a stack in the inventory")
	world.apply(1, {"type": "move_item", "from": 9, "to": 0})
	check(slots[0] == "greys" and slots[9] == "scanner", "moving onto an item swaps them")
	check(not world.apply(1, {"type": "move_item", "from": 0, "to": 99}).ok, "bad slot refused")
	world.apply(1, {"type": "grab", "id": nest})
	check(slots.count("greys") == 1, "one stack however many")
	for i in 2:
		world.apply(1, {"type": "put", "id": nest})
	check(slots[0] == "" and slots.count("scanner") == 1, "an empty stack goes away")


func test_one_editor_at_a_time() -> void:
	var world := _world()
	world.add_player(2)
	var a := _machine(world, Vector3(10, 0, 0), "x...")
	var b := _machine(world, Vector3(20, 0, 0), "x...")
	check(world.apply(1, {"type": "open_editor", "id": a.id}).ok, "open")
	check(not world.apply(2, {"type": "open_editor", "id": a.id}).ok and not world.apply(2, {"type": "set_note", "id": a.id, "note": 5}).ok, "in use for others")
	check(world.apply(2, {"type": "open_editor", "id": b.id}).ok and world.apply(2, {"type": "set_note", "id": b.id, "note": 5}).ok, "different machines at once")
	world.apply(2, {"type": "close_editor", "id": a.id})
	check(a.editor == 1, "only the editor can close it")
	world.apply(1, {"type": "close_editor", "id": a.id})
	check(world.apply(2, {"type": "set_note", "id": a.id, "note": 5}).ok, "free again after closing")


func test_put_finds_one_that_fits() -> void:
	var world := _world()
	var machine := _machine(world, Vector3(10, 0, 0), "x...")
	world.carried[1] = [0, world.random_color()]
	check(world.apply(1, {"type": "put", "id": machine.id}).ok and machine.store == [0], "skips colorful ones when feeding a machine")


func _colorful(count: int) -> Array:
	return range(count).map(func(i: int) -> int: return 6 + i % 12)


func test_vat_goal_and_show() -> void:
	var world := _world()
	var id := _put_building(world, "vat", Vector3(20, 0, 0))
	var vat := world.vat()
	check(vat.id == id and world.placement_error("vat", Vector3(-20, 0, 0), 0.0) != "", "one vat at a time")
	world.carried[1] = [0]
	check(not world.apply(1, {"type": "put", "id": id}).ok, "greys can't join")
	var moments := []
	var cues := []
	world.show_moment.connect(func(_v: Vat, moment: String, count: int) -> void: moments.append([moment, world.step, count]))
	world.cue_decided.connect(func(_v: Vat, step: int, cue: String) -> void: cues.append([cue, step, step - world.step]))
	for i in 5:
		world.tick()
	world.carried[1] = _colorful(200)
	for i in 199:
		world.apply(1, {"type": "put", "id": id})
	_run(world, 3)
	check(moments.is_empty() and cues.is_empty() and not world.revealed, "nothing happens one short of the goal")
	world.apply(1, {"type": "put", "id": id})
	world.tick()
	check(vat.showing and vat.show_start % 16 == 0 and not world.apply(1, {"type": "remove", "id": id}).ok, "the show starts on a bar, and can't be interrupted")
	world.carried[1] = _colorful(3)
	world.apply(1, {"type": "put", "id": id})
	while moments.is_empty():
		check(not world.revealed, "secret until the squish") if world.step % 16 == 0 else null
		world.tick()
	check(moments[0][0] == "squish" and moments[0][1] % 16 == 0 and moments[0][2] == 201, "squished all at once, on the first beat of a bar")
	check(world.revealed and vat.store.is_empty() and world.squished == 201 and world.goal() == 500, "revealed, and a bigger goal")
	for i in 2:
		check(world.apply(1, {"type": "put", "id": id}).ok, "still takes arrivals during the show")
	check(vat.is_goal_hidden(world) and world.bottles == 0, "new goal is a surprise until the launch is over")
	_run(world, 5)
	check(moments.map(func(m: Array) -> String: return m[0]) == ["squish", "launch", "done"] and world.bottles == 1, "launched once")
	check(cues.size() == 7 and cues.all(func(c: Array) -> bool: return c[2] == 4 and c[1] % 4 == 0), "every sound is announced early and lands on a beat")
	check(vat.store.size() == 2 and not vat.showing, "arrivals count towards the next goal")
	check(world.apply(1, {"type": "remove", "id": id}).ok and world.carried[1].size() == 2, "removing it gives them back")


func test_vat_goals_keep_growing() -> void:
	var world := _world()
	var last := 0
	for i in 12:
		check(world.goal() > last, "goal %d is bigger" % i)
		last = world.goal()
		world.goals_met += 1


func test_grey_blocks_the_vat_and_says_why() -> void:
	var world := _world()
	var vat := _put_building(world, "vat", Vector3(20, 0, 0))
	var junction := _put_building(world, "junction", Vector3(20, 0, 8))
	_pipe(world, junction, 2, vat, 3)
	world.buildings[junction].store.append_array([7, 0, 8])
	_run(world, 2)
	check(world.vat().store == [7] and world.vat().status(world).begins_with("Only colorful"), "a grey waits at the door")


## Nothing a player can read may give the surprise away.
func test_no_spoilers_before_the_reveal() -> void:
	var banned := RegEx.create_from_string("(?i)sauce|squish|recycl|teriyaki|bottle")
	var texts := [Controls.HELP]
	for kind in Tuning.building_kinds():
		texts.append(Tuning.building(kind, "name"))
	var world := _world()
	var id := _put_building(world, "vat", Vector3(20, 0, 0))
	var view := WorldView.new()
	view.world = world
	texts.append_array([view.scan(id), view.describe(id), VatView.goal_text(world, world.vat()), world.apply(1, {"type": "place", "kind": "vat", "pos": Vector3.ZERO, "yaw": 0.0}).error])
	world.vat().showing = true
	texts.append(world.apply(1, {"type": "remove", "id": id}).error)
	check(texts.all(func(text: String) -> bool: return banned.search(text) == null), "no spoilers")
	check(VatView.goal_text(world, world.vat()) == "Fill the vat: 0 / 200 Murmurs", "goal wording")
	view.murmurs.free()
	view.confetti.free()
	view.free()


func test_models_can_be_swapped() -> void:
	var folder := "user://model_test/"
	DirAccess.make_dir_recursive_absolute(folder)
	for file in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder + file)
	FileAccess.open(folder + "Scanner.glb", FileAccess.WRITE).store_string("x")
	FileAccess.open(folder + "Scanner.glb.import", FileAccess.WRITE).store_string("x")
	check(ModelLibrary.find_model("scanner", folder) == folder + "Scanner.glb", "capital letters don't matter")
	FileAccess.open(folder + "scanner.glb.import", FileAccess.WRITE).store_string("x")
	check(ModelLibrary.find_model("scanner", folder) == folder + "Scanner.glb", "what's left of a deleted model is ignored")

	var scene := Node3D.new()
	for x: float in [-3.0, 5.0]:
		var part := MeshInstance3D.new()
		part.mesh = BoxMesh.new()
		part.position.x = x
		part.scale = Vector3.ONE * 2.0
		scene.add_child(part)
	var box := ModelLibrary._join_parts(scene).get_aabb()
	check(box.position.is_equal_approx(Vector3(-4, -1, -1)) and box.size.is_equal_approx(Vector3(10, 2, 2)), "every part is used, where it was put")
	scene.free()
	for kind in Tuning.building_kinds():
		check(ModelLibrary.mesh(kind) != null, "%s has a model" % kind)


func test_scanner_sounds() -> void:
	var folder := _sound_folder("[scanner]\nrattle=\"scanner.wav\"")
	for file in DirAccess.get_files_at(folder):
		if file.begins_with("scanner"):
			DirAccess.remove_absolute(folder + file)
	var bank := SoundBank.new(NoteMixer.new(), folder)
	bank.reload(44100)
	check(bank.rattles().is_empty() and bank.problems.any(func(p: String) -> bool: return "scanner" in p), "no scanner sounds is explained")
	for file: String in ["scanner.wav", "scanner1.wav", "scanner2.wav"]:
		DirAccess.copy_absolute(folder + "a3.wav", folder + file)
	bank.reload(44100)
	var held := HeldItem.new()
	held.setup(bank)
	check(held._sounds.size() == 3, "every matching file is used")
	var heard := {}
	var repeated := false
	for i in 200:
		var before := held._last
		held.rattle()
		repeated = repeated or held._last == before
		heard[held._last] = true
	check(heard.size() == 3 and not repeated, "all of them play, never the same one twice running")
	held.free()


func test_any_sound_can_have_versions() -> void:
	var folder := _sound_folder("[vat]\nsquish=\"boom.wav\"\n[strings_alto]\nwavs={\"A3\": \"low.wav\", \"E4\": \"low2.wav\"}\n[strings_bass]\nsoundfont=\"font.sf2\"\npreset=46")
	for file: String in ["boom.wav", "Boom1.wav", "boom_2.wav", "boom (3).wav", "boomerang.wav", "low.wav", "low1.wav", "low2.wav"]:
		DirAccess.copy_absolute(folder + "a3.wav", folder + file)
	for file: String in ["font.sf2", "font2.sf2"]:
		DirAccess.copy_absolute(folder + "good.sf2", folder + file)
	var bank := SoundBank.new(NoteMixer.new(), folder)
	bank.reload(int(AudioServer.get_mix_rate()))
	var count := func(pick: Callable) -> int:
		var ids := {}
		var last := -1
		for i in 100:
			var id: int = pick.call().id
			if id == last:
				return -1
			ids[id] = true
			last = id
		return ids.size()
	check(count.call(func() -> Dictionary: return bank.effect("vat", "squish")) == 4, "numbered files join in, but boomerang.wav doesn't")
	check(count.call(func() -> Dictionary: return bank.sample("strings_alto", 57, 0.125)) == 2, "recorded notes have versions, except files used for another note")
	check(count.call(func() -> Dictionary: return bank.sample("strings_bass", 40, 0.125)) == 2, "soundfonts have versions")
	check(not bank.problems.any(func(p: String) -> bool: return "strings" in p or "squish" in p), "no complaints: %s" % [bank.problems])


func test_only_murmurs_in_view_are_drawn() -> void:
	var batch := MurmurBatch.new()
	batch.setup(PackedColorArray([Color.WHITE]), 1)
	batch.set_detail(5.0, 12.0, 100.0, 20.0, 2, 3)
	var add := func(at: Vector3) -> void: batch.add(at, Vector3.BACK, 1.0, 0)
	var counts := func() -> Array:
		batch.finish()
		return range(4).map(func(list: int) -> int: return batch.get_count(list))
	batch.begin(Vector3.ZERO, [] as Array[Plane], 0.0)
	for z: float in [4.0, 3.0, 2.0, 10.0, 50.0, 99.0, 101.0]:
		add.call(Vector3(0, 0, z))
	check(counts.call() == [2, 2, 2, 4], "closest get the most detail, the distant ones none: %s" % [counts.call()])
	check(batch.get_buffer(0).size() == batch.get_capacity(0) * 16 and is_equal_approx(maxf(batch.get_buffer(0)[11], batch.get_buffer(0)[27]), 3.0), "the nearest two are in the detailed list")
	# Everything with x above 1 is out of view.
	batch.begin(Vector3.ZERO, [Plane(Vector3.RIGHT, 1.0)] as Array[Plane], 0.0)
	for x: float in [0.0, 1.2, 3.0, 50.0]:
		add.call(Vector3(x, 0, 0))
	check(counts.call() == [2, 0, 0, 3], "out of view isn't drawn, but may cast a shadow: %s" % [counts.call()])
	for i in 500:
		add.call(Vector3(0, 0, 30))
	check(counts.call()[2] == 500 and batch.get_capacity(2) >= 500, "lists grow as needed")


func test_light_murmur_models() -> void:
	var ball := SphereMesh.new()
	ball.radius = 0.2
	ball.height = 0.4
	var model := ArrayMesh.new()
	model.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, ball.get_mesh_arrays())
	var faces := func(mesh: Mesh) -> int: return mesh.get_faces().size() / 3
	check(faces.call(model) > 4000 and faces.call(MurmurModels.lighter(model, 1000)) <= 1000, "a heavy model gets lighter")
	var simplest := MurmurModels.simplest(model, null)
	check(faces.call(simplest) == 320, "the simplest model has 320 triangles")
	check(simplest.get_aabb().size.distance_to(Vector3.ONE * 0.4) < 0.03, "and is the same size")


func test_painted_sky() -> void:
	var folder := "user://sky_test/"
	DirAccess.make_dir_recursive_absolute(folder)
	for file in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder + file)
	FileAccess.open(folder + "sky.cfg", FileAccess.WRITE).store_string("[sun]\nsize=Color(1")
	check(not Tuning.reread("sky", folder) and Tuning.sky("sun", "height") != null, "a typo keeps the old settings")
	var sky := SkyView.new()
	sky.reload(folder)
	check(not sky.look.get_shader_parameter("painted"), "no pictures, so the plain sky shows")
	Image.create(8, 4, false, Image.FORMAT_RGBA8).save_png(folder + "sky.png")
	sky.reload(folder)
	check(sky.look.get_shader_parameter("painted") and sky.look.get_shader_parameter("sun") == null, "each picture is optional")
	check(SkyView.direction(0, 0).is_equal_approx(Vector3.FORWARD) and SkyView.direction(90, 0).is_equal_approx(Vector3.RIGHT), "side turns to the right")
	check(SkyView.direction(30, 90).is_equal_approx(Vector3.UP), "height 90 is straight up")
	check(sky.sun.basis.z.is_equal_approx(SkyView.direction(Tuning.sky("sun", "side"), Tuning.sky("sun", "height"))), "light comes from where the sun is drawn")
	sky.free()
