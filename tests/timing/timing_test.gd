extends Control
## Plays known patterns, records the game's own output, and measures where each
## note really landed. Runs by itself and prints a table.
##
## Each case plays 16th notes at the world tempo, with 4 notes at once every
## half bar. "godot" uses normal AudioStreamPlayers and "mixer" uses NoteMixer.
##
## Options after "--":  quit             close when finished
##                      only=mixer/harp  run only cases containing this text
##                      save=DIR         keep the recordings as WAV files

const RESULTS_FILE := "res://timing-results.txt"
const STEPS := 32
const CHORD_EVERY := 8
const LEAD_IN_STEPS := 8
const TARGET_MS := 5.0
const SEARCH_SECONDS := 0.05
const HARP := {"bank": 0, "preset": 46, "keys": [57, 62, 66, 71]}
## Four full-volume harp notes together would clip, which would spoil the test.
const HARP_VOLUME := 0.3
const CASES: Array[String] = [
	"godot/beep/60fps", "godot/harp/60fps", "godot/beep/10fps", "godot/harp/10fps",
	"mixer/beep/60fps", "mixer/harp/60fps", "mixer/beep/10fps", "mixer/harp/10fps",
	"mixer/beep/freezes", "mixer/harp/freezes",
]

var engine := AudioEngine.new()
var capture := AudioEffectCapture.new()
var options := {}
var sounds := {}
var sample_ids := {}
var wavs := {}
var players: Array[AudioStreamPlayer] = []

var clock: WorldClock
var scheduler: NoteScheduler
var frame_mode := ""
var recording := PackedVector2Array()
var recording_on := false
var rng := RandomNumberGenerator.new()
var failed := false
var cases_run := 0
var log_text := ""

@onready var output: RichTextLabel = $Output


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		var parts := arg.split("=", true, 1)
		options[parts[0]] = parts[1] if parts.size() > 1 else ""
	Engine.max_fps = 60
	rng.seed = 1
	capture.buffer_length = 4.0
	AudioServer.add_bus_effect(0, capture)
	add_child(engine)
	for i in 64:
		var player := AudioStreamPlayer.new()
		add_child(player)
		players.append(player)
	if not _make_sounds():
		_finish()
		return
	_say("Output: %s, %d Hz, delay about %.0f ms. Takes about a minute." % [
		AudioServer.get_driver_name(), engine.mix_rate, AudioServer.get_output_latency() * 1000.0])
	for kind: String in sounds:
		if not _check_probe(kind):
			failed = true
	_say("Error = how far each note is from its place in the beat, in ms.")
	_say("%-20s %6s %8s %8s %8s  %s" % ["case", "notes", "average", "worst", "chord", "result"])
	await get_tree().create_timer(0.5).timeout
	var only: String = options.get("only", "")
	for case in CASES:
		# "text".contains("") is false in Godot, so check for no filter first.
		if only.is_empty() or case.contains(only):
			cases_run += 1
			_say_status("Playing %s..." % case)
			await _run_case(case)
	_finish()


func _process(_delta: float) -> void:
	if recording_on:
		recording.append_array(capture.get_buffer(capture.get_frames_available()))
	if frame_mode == "10fps":
		OS.delay_msec(100)
	elif frame_mode == "freezes" and rng.randf() < 0.2:
		OS.delay_msec(rng.randi_range(50, 400))


func _run_case(case: String) -> void:
	var parts := case.split("/")
	var use_mixer := parts[0] == "mixer"
	var kind := parts[1]
	var late_before := engine.mixer.get_late_notes()
	var cfg := ConfigFile.new()
	cfg.load("res://data/tuning.cfg")
	clock = WorldClock.new(engine.mix_rate, cfg.get_value("clock", "bpm"))
	capture.clear_buffer()
	recording.clear()
	recording_on = true
	var record_start := engine.frames_mixed()
	clock.anchor_frame = record_start + roundi(LEAD_IN_STEPS * clock.frames_per_step())
	scheduler = NoteScheduler.new(clock, cfg.get_value("audio", "lookahead_seconds"))
	frame_mode = parts[2]

	if use_mixer:
		scheduler.step_due.connect(func(step: int, frame: int) -> void:
			for note in _notes(step):
				engine.mixer.schedule(sample_ids[kind][note], frame))
		while scheduler.next_step < STEPS:
			scheduler.update(engine.frames_mixed())
			await get_tree().process_frame
	else:
		var step := 0
		var player := 0
		while step < STEPS:
			var now := engine.frames_mixed() + AudioServer.get_time_since_last_mix() * engine.mix_rate
			while step < STEPS and now >= clock.frame_at_step(step):
				for note in _notes(step):
					players[player].stream = wavs[kind][note]
					players[player].play()
					player = (player + 1) % players.size()
				step += 1
			await get_tree().process_frame

	var end := clock.frame_at_step(STEPS) + engine.mix_rate / 2
	while engine.frames_mixed() < end:
		await get_tree().process_frame
	frame_mode = ""
	await get_tree().process_frame
	await get_tree().process_frame
	recording_on = false
	for player in players:
		player.stop()
	if options.has("save"):
		_save(options["save"].path_join(case.replace("/", "_") + ".wav"))
	_measure(case, kind, record_start, engine.mixer.get_late_notes() - late_before)
	engine.mixer.clear_notes()
	await get_tree().create_timer(0.2).timeout


## Which of the 4 sounds play on a step.
func _notes(step: int) -> Array:
	return [0, 1, 2, 3] if step % CHORD_EVERY == 0 else [step % 4]


## Finds every note. Returns errors in ms, chord spreads in ms, and notes lost.
func _find_notes(kind: String, record_start: int, reach: int) -> Dictionary:
	var probe := TimingProbe.new()
	probe.set_recording(recording)
	var errors: Array[float] = []
	var spreads: Array[float] = []
	var lost := 0
	for step in STEPS:
		var from := clock.frame_at_step(step) - record_start - reach
		var notes := _notes(step)
		var found := {}
		# Find each note, take it out, and repeat so chord notes don't hide each other.
		for attempt in (6 if notes.size() > 1 else 1):
			for note in notes:
				if found.has(note):
					probe.add(sounds[kind][note], from + int(found[note].x), found[note].y)
				var hit := probe.find(sounds[kind][note], from, from + 2 * reach)
				if hit.x >= 0:
					probe.add(sounds[kind][note], from + int(hit.x), -hit.y)
				found[note] = hit
		var here: Array[float] = []
		for note in notes:
			if found[note].x < 0 or found[note].y < 0.5:
				lost += 1
			else:
				here.append((found[note].x - reach) * 1000.0 / engine.mix_rate)
		errors.append_array(here)
		if here.size() > 1:
			spreads.append(here.max() - here.min())
	return {"errors": errors, "spreads": spreads, "lost": lost}


## Checks the measuring itself: fakes a recording with known errors and makes
## sure they're all found to the exact frame.
func _check_probe(kind: String) -> bool:
	clock = WorldClock.new(engine.mix_rate)
	clock.anchor_frame = engine.mix_rate
	var probe_in := TimingProbe.new()
	var blank := PackedVector2Array()
	blank.resize(clock.frame_at_step(STEPS) + 3 * engine.mix_rate)
	probe_in.set_recording(blank)
	var known: Array[float] = []
	for step in STEPS:
		var together := rng.randi_range(-1500, 1500)
		for note: int in _notes(step):
			# Half the chords land together and half are scattered.
			var shift := together if step % (2 * CHORD_EVERY) == 0 else rng.randi_range(-1500, 1500)
			probe_in.add(sounds[kind][note], clock.frame_at_step(step) + shift, 1.0)
			known.append(shift * 1000.0 / engine.mix_rate)
	recording = probe_in.get_recording()
	var result := _find_notes(kind, 0, roundi(SEARCH_SECONDS * engine.mix_rate))
	recording.clear()
	var wrong := 0
	for i in known.size():
		if result.lost > 0 or absf(known[i] - result.errors[i]) > 0.001:
			wrong += 1
	_say("Measuring check, %s: %d of %d faked errors found exactly" % [kind, known.size() - wrong, known.size()])
	return wrong == 0


func _measure(case: String, kind: String, record_start: int, late: int) -> void:
	var slow_godot := case.begins_with("godot") and case.ends_with("10fps")
	var reach := roundi((0.15 if slow_godot else SEARCH_SECONDS) * engine.mix_rate)
	var result := _find_notes(kind, record_start, reach)
	var errors: Array[float] = result.errors
	var spreads: Array[float] = result.spreads
	var lost: int = result.lost
	if errors.is_empty():
		_say("%-20s nothing was recorded" % case)
		failed = true
		return
	# A fixed delay is only the sound card's latency, so measure around the middle.
	var sorted := errors.duplicate()
	sorted.sort()
	var middle: float = sorted[sorted.size() / 2]
	var worst := 0.0
	var total := 0.0
	for e in errors:
		worst = maxf(worst, absf(e - middle))
		total += absf(e - middle)
	var chord: float = spreads.max() if spreads else 0.0
	var ok := worst <= TARGET_MS and chord <= TARGET_MS and lost == 0 and late == 0 and scheduler.missed_steps == 0
	if case.begins_with("mixer") and not ok:
		failed = true
	var note := "" if lost + late + scheduler.missed_steps == 0 else "  (lost %d, late %d, missed steps %d)" % [lost, late, scheduler.missed_steps]
	_say("%-20s %6d %8.3f %8.3f %8.3f  %s%s" % [case, errors.size(), total / errors.size(), worst, chord, "ok" if ok else "OVER 5 ms" if worst > TARGET_MS or chord > TARGET_MS else "FAIL", note])


func _make_sounds() -> bool:
	var beeps: Array[PackedVector2Array] = []
	for hz: float in [700.0, 1000.0, 1430.0, 1900.0]:
		var beep := PackedVector2Array()
		for i in roundi(0.06 * engine.mix_rate):
			var t := float(i) / engine.mix_rate
			beep.append(Vector2.ONE * 0.2 * sin(TAU * hz * t) * minf(1.0, t / 0.001) * (1.0 - t / 0.06))
		beeps.append(beep)
	var font := SoundFont.new()
	if font.load_file("res://assets/sounds/placeholder.sf2") != OK:
		_say("Could not load the placeholder soundfont.")
		failed = true
		return false
	var harps: Array[PackedVector2Array] = []
	for key: int in HARP.keys:
		var harp := font.render_note(HARP.bank, HARP.preset, key, 0.125, 2.0, engine.mix_rate)
		for i in harp.size():
			harp[i] *= HARP_VOLUME
		harps.append(harp)
	sounds = {"beep": beeps, "harp": harps}
	for kind: String in sounds:
		sample_ids[kind] = []
		wavs[kind] = []
		for frames: PackedVector2Array in sounds[kind]:
			sample_ids[kind].append(engine.mixer.add_sample(frames))
			wavs[kind].append(_to_wav(frames))
	return true


func _to_wav(frames: PackedVector2Array) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(frames.size() * 4)
	for i in frames.size():
		data.encode_s16(i * 4, clampi(roundi(frames[i].x * 32767.0), -32768, 32767))
		data.encode_s16(i * 4 + 2, clampi(roundi(frames[i].y * 32767.0), -32768, 32767))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.stereo = true
	wav.mix_rate = engine.mix_rate
	wav.data = data
	return wav


func _save(path: String) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	_to_wav(recording).save_to_wav(path)


func _say_status(text: String) -> void:
	get_window().title = text


func _say(text: String) -> void:
	print(text)
	log_text += text + "\n"
	output.append_text(text + "\n")


func _finish() -> void:
	if options.has("save"):
		for kind: String in sounds:
			for i in 4:
				_to_wav(sounds[kind][i]).save_to_wav(options["save"].path_join("sound_%s_%d.wav" % [kind, i]))
	if cases_run == 0:
		failed = true
		_say("No cases ran, so nothing was tested.")
	_say("FAILED" if failed else "Finished: every mixer case met the %.0f ms target." % TARGET_MS)
	_say_status("Timing test finished")
	var file := FileAccess.open(RESULTS_FILE, FileAccess.WRITE)
	if file:
		file.store_string("%s, Godot %s\n%s" % [OS.get_name(), Engine.get_version_info().string, log_text])
		file.close()
		_say("Results saved to " + ProjectSettings.globalize_path(RESULTS_FILE))
	if options.has("quit"):
		engine.shut_down()
		await get_tree().create_timer(0.3).timeout
		get_tree().quit(1 if failed else 0)
