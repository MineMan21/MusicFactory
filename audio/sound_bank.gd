class_name SoundBank
extends RefCounted
## Turns "this machine, this note" into a sample, using the sound map.
##
## Nothing outside this file knows about sound files. If one is missing or broken,
## a placeholder plays instead and [member problems] says why.
##
## Any sound can have several versions: squish.wav is joined by squish1.wav,
## squish2.wav and so on. One is picked at random each time.

const FOLDER := "res://assets/sounds/"
const LONGEST_SECONDS := 3.0
const FADE_SECONDS := 0.05
## How far to look for the nearest note a soundfont does have, in semitones.
const NEAREST := 36
## How loud sounds that aren't notes are, next to the instruments.
const EFFECT_LOUDNESS := 1.5
const RATTLE_LOUDNESS := 0.25

var mixer: NoteMixer
var mix_rate: int
var folder: String
var problems: Array[String] = []

var _map := ConfigFile.new()
## By file name. Holds a SoundFont or AudioStreamWAV, or null if it's broken.
var _files := {}
## Every file name the map mentions, in lower case.
var _named := {}
## "kind/note/length" -> versions, each {"id", "gain"}
var _samples := {}
## "kind/file" -> gain
var _gains := {}
## Which version played last, so it isn't picked twice in a row.
var _last := {}


func _init(p_mixer: NoteMixer, p_folder := FOLDER) -> void:
	mixer = p_mixer
	folder = p_folder


## Reads everything again. Notes already ringing finish with their old sound.
func reload(p_mix_rate: int) -> void:
	mix_rate = p_mix_rate
	problems.clear()
	for versions: Array in _samples.values():
		for version: Dictionary in versions:
			mixer.remove_sample(version.id)
	_samples.clear()
	_files.clear()
	_gains.clear()
	_named.clear()
	_map = ConfigFile.new()
	if _map.load(folder + "sound_map.cfg") != OK:
		_problem("sound_map.cfg is missing or has a typo")
	for section in _map.get_sections():
		for key in _map.get_section_keys(section):
			var value: Variant = _map.get_value(section, key)
			for file: Variant in (value.values() if value is Dictionary else [value]):
				_named[str(file).to_lower()] = true
	for cue: String in Vat.CUES.values():
		effect("vat", cue)
	for kind in Tuning.building_kinds():
		if Tuning.building(kind, "role", "") != "machine":
			continue
		var lowest: int = Tuning.building(kind, "lowest_note")
		for note in 12:
			sample(kind, lowest + note, 0.125)


## A note held this long, as {"id": sample id, "gain"}.
func sample(kind: String, midi: int, hold_seconds: float) -> Dictionary:
	var key := "%s/%d/%d" % [kind, midi, roundi(hold_seconds * 1000)]
	if not _samples.has(key):
		_samples[key] = []
		for file in _note_files(kind, midi):
			var frames := _render(kind, file, midi, hold_seconds)
			if not frames.is_empty():
				_samples[key].append({"id": mixer.add_sample(frames), "gain": _note_gain(kind, file)})
		_use_placeholder_if_empty(key, kind, midi)
	return _pick(key)


## A sound that isn't a note, such as vat/squish.
func effect(section: String, cue: String) -> Dictionary:
	var key := "%s/%s" % [section, cue]
	if not _samples.has(key):
		_samples[key] = []
		for version in _effect_versions(section, cue, EFFECT_LOUDNESS):
			_samples[key].append({"id": mixer.add_sample(version.frames), "gain": version.gain})
		_use_placeholder_if_empty(key, section, 60)
	return _pick(key)


## The scanner's sounds, which don't go through the mixer: {"stream", "db"}.
func rattles() -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	for version in _effect_versions("scanner", "rattle", RATTLE_LOUDNESS):
		found.append({"stream": version.wav, "db": linear_to_db(maxf(version.gain, 0.00001))})
	return found


## Random, but never the same twice running.
static func pick_other(count: int, last: int) -> int:
	if count < 2:
		return 0
	return randi() % count if last < 0 else (last + 1 + randi() % (count - 1)) % count


func _pick(key: String) -> Dictionary:
	var versions: Array = _samples[key]
	_last[key] = pick_other(versions.size(), _last.get(key, -1) if _last.get(key, -1) < versions.size() else -1)
	return versions[_last[key]]


func _use_placeholder_if_empty(key: String, section: String, midi: int) -> void:
	if _samples[key].is_empty():
		var frames := _placeholder(midi)
		_samples[key].append({"id": mixer.add_sample(frames), "gain": _even_out(section, frames)})


func _effect_versions(section: String, cue: String, loudness: float) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	if not _map.has_section_key(section, cue):
		_problem("%s has no %s sound in sound_map.cfg" % [section, cue])
		return found
	loudness *= float(_map.get_value(section, cue + "_volume", 1.0))
	for file in _versions_of(str(_map.get_value(section, cue))):
		var wav := _open(file, section) as AudioStreamWAV
		var frames := _read_wav(wav, 1.0, LONGEST_SECONDS) if wav else PackedVector2Array()
		if not frames.is_empty():
			found.append({"wav": wav, "frames": frames, "gain": _even_out(section, frames) * loudness})
	return found


## The files for one name in the map. "pluck.wav" also finds pluck1.wav, pluck2.wav
## and so on, unless the map uses those for something else. * matches anything.
func _versions_of(file_name: String) -> Array[String]:
	var wanted := file_name.to_lower()
	var numbered := RegEx.create_from_string("^[ _-]?\\(?\\d+\\)?$")
	var found: Array[String] = []
	for file in DirAccess.get_files_at(folder):
		var lower := file.to_lower()
		var fits := lower == wanted
		if "*" in wanted:
			fits = lower.match(wanted)
		elif not fits and lower.get_extension() == wanted.get_extension() and lower.begins_with(wanted.get_basename()) and not _named.has(lower):
			fits = numbered.search(lower.get_basename().trim_prefix(wanted.get_basename())) != null
		if fits:
			found.append(file)
	if found.is_empty():
		found.append(file_name)
	return found


func _note_gain(kind: String, file: String) -> float:
	var key := "%s/%s" % [kind, file]
	if not _gains.has(key):
		_gains[key] = _even_out(kind, _render(kind, file, int(Tuning.building(kind, "lowest_note")) + 6, 0.125))
	return _gains[key]


## Brings every sound to the same loudness, then applies the map's volume.
func _even_out(kind: String, frames: PackedVector2Array) -> float:
	var measured := NoteMixer.measure(frames, mix_rate)
	return Tuning.value("mix", "loudness") / maxf(measured.x, 0.0001) * float(_map.get_value(kind, "volume", 1.0))


## Versions of the sound for this note. Empty if the map has nothing usable.
func _note_files(kind: String, midi: int) -> Array[String]:
	if _map.has_section_key(kind, "wavs"):
		var nearest := _nearest_recording(kind, midi)
		return _versions_of(str(_map.get_value(kind, "wavs")[nearest])) if nearest else [] as Array[String]
	if _map.has_section_key(kind, "soundfont"):
		return _versions_of(str(_map.get_value(kind, "soundfont")))
	_problem("%s has no sound in sound_map.cfg" % kind)
	return []


func _render(kind: String, file: String, midi: int, hold: float) -> PackedVector2Array:
	var sound := _open(file, kind)
	if sound is SoundFont:
		return _render_soundfont(sound, kind, file, midi, hold)
	if sound is AudioStreamWAV:
		return _read_wav(sound, pow(2.0, (midi - _recorded_note(kind, file, midi)) / 12.0), hold)
	return PackedVector2Array()


func _render_soundfont(font: SoundFont, kind: String, file: String, midi: int, hold: float) -> PackedVector2Array:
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


## The note name in the map's wavs that's closest to this note, or "".
func _nearest_recording(kind: String, midi: int) -> String:
	var wavs: Variant = _map.get_value(kind, "wavs")
	var nearest := ""
	if wavs is Dictionary:
		for note_name: Variant in wavs:
			var note := NoteNames.parse(str(note_name))
			if note < 0 or note_name is not String:
				_problem("%s: \"%s\" isn't a note name like A3 or C#4" % [kind, note_name])
			elif nearest == "" or absi(note - midi) < absi(NoteNames.parse(nearest) - midi):
				nearest = note_name
	if nearest == "":
		_problem("%s has no usable wavs in sound_map.cfg" % kind)
	return nearest


## Which note a recording was made at. One file can stand for several notes.
func _recorded_note(kind: String, file: String, midi: int) -> int:
	var best := -1
	var wavs: Dictionary = _map.get_value(kind, "wavs")
	for note_name: Variant in wavs:
		var note := NoteNames.parse(str(note_name))
		if note >= 0 and file in _versions_of(str(wavs[note_name])) and (best < 0 or absi(note - midi) < absi(best - midi)):
			best = note
	return best if best >= 0 else midi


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
