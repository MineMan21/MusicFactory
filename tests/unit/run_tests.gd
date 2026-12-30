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
