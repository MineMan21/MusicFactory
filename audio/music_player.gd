class_name MusicPlayer
extends Node
## Sends the notes that machines decide on to the mixer, and keeps each machine's
## volume and direction right for where the listener is.

const PAN := 0.7

var engine: AudioEngine
var world: World
var bank: SoundBank
## Notes that came too late to play on time, because the game froze.
var dropped: int = 0

var _slots: Dictionary[int, int] = {}
var _free_slots: Array[int] = []


func start(p_engine: AudioEngine, p_world: World) -> void:
	engine = p_engine
	world = p_world
	bank = SoundBank.new(engine.mixer)
	bank.reload(engine.mix_rate)
	# Big rows play many notes at once. This keeps them from distorting.
	AudioServer.add_bus_effect(0, AudioEffectHardLimiter.new())
	for i in range(1023, -1, -1):
		_free_slots.append(i)
	world.note_decided.connect(_play)
	world.cue_decided.connect(_play_cue)
	world.building_removed.connect(func(building: Building) -> void:
		if _slots.has(building.id):
			_free_slots.push_front(_slots[building.id])
			_slots.erase(building.id))


## Call every frame with the player's camera.
func listen_from(ears: Transform3D) -> void:
	for id: int in world.buildings:
		if world.buildings[id] is Machine or world.buildings[id] is Vat:
			_place(id, ears)


## Plays a note straight away, off the beat, so an edit can be heard.
func preview(machine: Machine, note: int) -> void:
	var gain := bank.volume(machine.kind) * 0.7
	engine.mixer.schedule(bank.sample(machine.kind, machine.midi_note(note), world.clock.seconds_per_step()), engine.frames_mixed() + 1024, gain, gain, _slots.get(machine.id, -1))


func _place(id: int, ears: Transform3D) -> void:
	if not _slots.has(id):
		if _free_slots.is_empty():
			return
		_slots[id] = _free_slots.pop_back()
	var way := (world.buildings[id].pos + Vector3.UP * 1.5) - ears.origin
	var distance := way.length()
	var gain: float = 1.0 / (1.0 + distance / Tuning.value("mix", "half_distance"))
	# Right beside the player, sound comes from everywhere rather than one ear.
	var side := ears.basis.x.dot(way) / maxf(distance, 0.01) * PAN * clampf(distance / 3.0, 0.0, 1.0)
	var angle := (side + 1.0) * PI / 4.0
	engine.mixer.set_emitter(_slots[id], gain * cos(angle) * sqrt(2.0), gain * sin(angle) * sqrt(2.0))


func _play(machine: Machine, step: int, midi: int, length: int) -> void:
	_schedule(machine, step, bank.sample(machine.kind, midi, length * world.clock.seconds_per_step()))


func _play_cue(vat: Vat, step: int, cue: String) -> void:
	_schedule(vat, step, bank.effect(vat.kind, cue))


func _schedule(building: Building, step: int, sample: int) -> void:
	var frame := world.clock.frame_at_step(step)
	if frame < engine.frames_mixed():
		dropped += 1
		return
	var gain := bank.volume(building.kind)
	engine.mixer.schedule(sample, frame, gain, gain, _slots.get(building.id, -1))
