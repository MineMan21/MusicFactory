class_name SoundBank
extends RefCounted
## Turns "this machine, this note" into a sample, using the sound map.
##
## Nothing outside this file knows about sound files. If one is missing or broken,
## a placeholder plays instead and [member problems] says why.

const FOLDER := "res://assets/sounds/"
const LONGEST_SECONDS := 3.0
const FADE_SECONDS := 0.05
## How far to look for the nearest note a soundfont does have, in semitones.
const NEAREST := 36

var mixer: NoteMixer
var mix_rate: int
var folder: String
var problems: Array[String] = []

var _map := ConfigFile.new()
## By file name. Holds a SoundFont or AudioStreamWAV, or null if it's broken.
var _files := {}
## "kind/note/length" -> sample id
var _samples := {}
var _volumes := {}


func _init(p_mixer: NoteMixer, p_folder := FOLDER) -> void:
	mixer = p_mixer
	folder = p_folder


## Reads everything again. Notes already ringing finish with their old sound.
func reload(p_mix_rate: int) -> void:
	mix_rate = p_mix_rate
	problems.clear()
	for id: int in _samples.values():
		mixer.remove_sample(id)
	_samples.clear()
	_files.clear()
	_volumes.clear()
	_map = ConfigFile.new()
	if _map.load(folder + "sound_map.cfg") != OK:
		_problem("sound_map.cfg is missing or has a typo")
	for cue: String in Vat.CUES.values():
		effect("vat", cue)
	for kind in Tuning.building_kinds():
		if Tuning.building(kind, "role", "") != "machine":
			continue
		var lowest: int = Tuning.building(kind, "lowest_note")
		_volumes[kind] = _even_out(kind, _render(kind, lowest + 6, 0.125))
		for note in 12:
			sample(kind, lowest + note, 0.125)


## Sample id for a note held this long.
func sample(kind: String, midi: int, hold_seconds: float) -> int:
	var key := "%s/%d/%d" % [kind, midi, roundi(hold_seconds * 1000)]
	if not _samples.has(key):
		_samples[key] = mixer.add_sample(_render(kind, midi, hold_seconds))
	return _samples[key]


## Sample id for a sound that isn't a note, such as vat/squish.
func effect(section: String, cue: String) -> int:
	var key := "%s/%s" % [section, cue]
	if not _samples.has(key):
		var frames := PackedVector2Array()
		if _map.has_section_key(section, cue):
			var wav := _open(str(_map.get_value(section, cue)), section) as AudioStreamWAV
			if wav:
				frames = _read_wav(wav, 1.0, LONGEST_SECONDS)
		else:
			_problem("%s has no %s sound in sound_map.cfg" % [section, cue])
		_samples[key] = mixer.add_sample(frames if not frames.is_empty() else _placeholder(60))
		_volumes[section] = float(_map.get_value(section, "volume", 1.0))
	return _samples[key]


## Every sound that fits a name like "scanner*.wav", evened out in loudness, as
## {"stream", "db"}. quiet is how loud they should be next to the instruments.
func variations(section: String, cue: String, quiet: float) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	var pattern := str(_map.get_value(section, cue, ""))
	var files := Array(DirAccess.get_files_at(folder))
	for file: String in files.filter(func(f: String) -> bool: return f.matchn(pattern)):
		var wav := _open(file, section) as AudioStreamWAV
		if wav:
			var loudness := maxf(NoteMixer.measure(_read_wav(wav, 1.0, LONGEST_SECONDS), mix_rate).x, 0.001)
			var gain: float = Tuning.value("mix", "loudness") * quiet / loudness * float(_map.get_value(section, "volume", 1.0))
			found.append({"stream": wav, "db": linear_to_db(maxf(gain, 0.00001))})
	if found.is_empty():
		_problem("%s has no working %s sound in sound_map.cfg" % [section, cue])
	return found


func volume(kind: String) -> float:
	return _volumes[kind]


## Brings every machine to the same loudness, then applies the map's volume.
func _even_out(kind: String, frames: PackedVector2Array) -> float:
	var measured := NoteMixer.measure(frames, mix_rate)
	return Tuning.value("mix", "loudness") / maxf(measured.x, 0.0001) * float(_map.get_value(kind, "volume", 1.0))


func _render(kind: String, midi: int, hold: float) -> PackedVector2Array:
	var frames := PackedVector2Array()
	if _map.has_section_key(kind, "wavs"):
		frames = _render_wav(kind, midi, hold)
	elif _map.has_section_key(kind, "soundfont"):
		frames = _render_soundfont(kind, midi, hold)
	else:
		_problem("%s has no sound in sound_map.cfg" % kind)
	return frames if not frames.is_empty() else _placeholder(midi)


func _render_soundfont(kind: String, midi: int, hold: float) -> PackedVector2Array:
	var file := str(_map.get_value(kind, "soundfont"))
	var font := _open(file, kind) as SoundFont
	if not font:
		return PackedVector2Array()
	var bank := int(_map.get_value(kind, "bank", 0))
	var preset := int(_map.get_value(kind, "preset", 0))
	if not font.get_presets().any(func(p: Dictionary) -> bool: return p.bank == bank and p.preset == preset):
		_problem("%s: %s has no preset %d in bank %d" % [kind, file, preset, bank])
		return PackedVector2Array()
	for distance in NEAREST + 1:
		for key: int in ([midi] if distance == 0 else [midi - distance, midi + distance]):
			if key < 0 or key > 127:
				continue
			# Made at another rate, then played at the normal one, to shift the pitch.
			var ratio := pow(2.0, (midi - key) / 12.0)
			var frames := font.render_note(bank, preset, key, hold * ratio, LONGEST_SECONDS * ratio, roundi(mix_rate / ratio))
			if not frames.is_empty():
				return frames
	_problem("%s: preset %d in %s is silent" % [kind, preset, file])
	return PackedVector2Array()


func _render_wav(kind: String, midi: int, hold: float) -> PackedVector2Array:
	var wavs: Variant = _map.get_value(kind, "wavs")
	var nearest := -1
	var file := ""
	if wavs is Dictionary:
		for note_name: Variant in wavs:
			var note := NoteNames.parse(str(note_name))
			if note < 0:
				_problem("%s: \"%s\" isn't a note name like A3 or C#4" % [kind, note_name])
			elif nearest < 0 or absi(note - midi) < absi(nearest - midi):
				nearest = note
				file = str(wavs[note_name])
	if nearest < 0:
		_problem("%s has no usable wavs in sound_map.cfg" % kind)
		return PackedVector2Array()
	var wav := _open(file, kind) as AudioStreamWAV
	if not wav:
		return PackedVector2Array()
	return _read_wav(wav, pow(2.0, (midi - nearest) / 12.0), hold)


func _read_wav(wav: AudioStreamWAV, ratio: float, hold: float) -> PackedVector2Array:
	var playback := wav.instantiate_playback()
	playback.start()
	var looped := wav.loop_mode != AudioStreamWAV.LOOP_DISABLED
	var wanted := roundi((hold + FADE_SECONDS if looped else LONGEST_SECONDS) * mix_rate)
	var frames := PackedVector2Array()
	while frames.size() < wanted and playback.is_playing():
		var more := playback.mix_audio(ratio, mini(4096, wanted - frames.size()))
		if more.is_empty():
			break
		frames.append_array(more)
	# Looped or cut-off sounds would click without a fade.
	if frames.size() >= wanted:
		var fade := mini(roundi(FADE_SECONDS * mix_rate), frames.size())
		for i in fade:
			frames[frames.size() - 1 - i] *= float(i) / fade
	return frames


func _open(file: String, kind: String) -> RefCounted:
	if not _files.has(file):
		_files[file] = null
		var path := folder + file
		if not FileAccess.file_exists(path):
			_problem("%s: %s isn't in the sounds folder" % [kind, file])
		elif file.get_extension().to_lower() == "sf2":
			var font := SoundFont.new()
			if font.load_file(path) == OK:
				_files[file] = font
		elif file.get_extension().to_lower() == "wav":
			var wav := AudioStreamWAV.load_from_file(ProjectSettings.globalize_path(path))
			if wav and not wav.data.is_empty():
				_files[file] = wav
		if FileAccess.file_exists(path) and _files[file] == null:
			_problem("%s: %s can't be read. Use an .sf2 or .wav file" % [kind, file])
	return _files[file]


## A plain soft pluck, so a missing sound is still in tune and in time.
func _placeholder(midi: int) -> PackedVector2Array:
	var hz := 440.0 * pow(2.0, (midi - 69) / 12.0)
	var frames := PackedVector2Array()
	frames.resize(roundi(0.5 * mix_rate))
	for i in frames.size():
		var t := float(i) / mix_rate
		frames[i] = Vector2.ONE * 0.3 * sin(TAU * hz * t) * exp(-t * 7.0) * minf(1.0, t * 500.0) * (1.0 - t / 0.5)
	return frames


func _problem(text: String) -> void:
	if text not in problems:
		problems.append(text)
		push_warning("Sound: " + text)
