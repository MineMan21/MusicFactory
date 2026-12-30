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
	check(mixer.get_active_voices() == 512, "voices are capped")
	var begin := Time.get_ticks_usec()
	_mix(playback, 44100)
	var load_percent := (Time.get_ticks_usec() - begin) / 10000.0
	print("Mixing 512 notes at once uses %.1f%% of one CPU core" % load_percent)
	check(load_percent < 50.0, "mixer keeps up with 512 notes")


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
	var total := 0
	for building: Building in world.buildings.values():
		total += building.store.size()
		if building is Nest:
			total += building.count + building.hand_only
	for pipe: Pipe in world.pipes.values():
		total += pipe.looks.size()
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
		world.tick()
		top = maxi(top, pipe.meter.per_bar())
		for k in range(1, pipe.places.size()):
			ordered = ordered and pipe.places[k - 1] - pipe.places[k] >= pipe.spacing - 0.001
			ordered = ordered and pipe.places[k] >= pipe.last_places[k] - 0.001
	check(top == 40, "a full pipe carries its capacity of 40 per bar, got %d" % top)
	check(ordered, "nobody overlaps or goes backwards")
	check(world.buildings[b].store.size() == 200 and pipe.is_backed_up(), "a full end backs the pipe up")
	var most := int(pipe.path.length / pipe.spacing) + 1
	check(pipe.looks.size() <= most and pipe.looks.size() >= most - 1, "the pipe is packed, not overfilled")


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
			{"type": "place", "kind": ["vacuum", "junction", "bin"][random.randi() % 3], "pos": spot, "yaw": random.randf() * TAU},
			{"type": "connect", "from": [id, random.randi() % 4], "to": [ids[random.randi() % ids.size()], random.randi() % 4]},
			{"type": "connect", "from": [id, 0], "to": [ids[random.randi() % ids.size()], 0]},
			{"type": "remove", "id": id if random.randf() < 0.2 else -1},
			{"type": "grab", "id": id},
			{"type": "put", "id": id},
		][random.randi() % 6]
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
