class_name HeldItem
extends Node3D
## The item in the player's hand, and the scanner's rattle.

const REST := Vector3(0.34, -0.25, -0.62)

var _models := {}
var _held := ""
var _raise := 0.0
var _shake := 0.0
var _rattle := AudioStreamPlayer.new()
## The scanner's sounds, from SoundBank.variations().
var _sounds: Array[Dictionary] = []
var _last := -1


func _init() -> void:
	position = REST
	scale = Vector3.ONE * 0.75
	add_child(_rattle)


## Call again after changing sounds or data/items.cfg.
func setup(bank: SoundBank) -> void:
	_sounds = bank.variations("scanner", "rattle", 0.25)
	_last = -1
	for item: String in _models:
		_fit_hand(_models[item], item)


func hold(item: String) -> void:
	if item == _held:
		return
	_held = item
	_raise = 0.0
	if item and Tuning.item(item, "held") and not _models.has(item):
		var model := ModelLibrary.instance(item)
		model.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_fit_hand(model, item)
		add_child(model)
		_models[item] = model
	for id: String in _models:
		_models[id].visible = id == item


## Centres the model in the hand at the right size, however it was made.
func _fit_hand(model: MeshInstance3D, item: String) -> void:
	var box := model.mesh.get_aabb()
	var turn: Vector3 = Tuning.item(item, "held_turn")
	var size: float = Tuning.item(item, "held_size") / maxf(box.get_longest_axis_size(), 0.0001)
	model.basis = Basis.from_euler(turn * PI / 180.0).scaled(Vector3.ONE * size)
	model.position = model.basis * -box.get_center()


## The vibraslap's rattle, for when the scanner is used. Picks a sound at random,
## but never the same one twice in a row.
func rattle() -> void:
	_shake = 1.0
	if _sounds.is_empty():
		return
	var choices := range(_sounds.size()).filter(func(i: int) -> bool: return i != _last or _sounds.size() == 1)
	_last = choices.pick_random()
	_rattle.stream = _sounds[_last].stream
	_rattle.volume_db = _sounds[_last].db
	_rattle.play()


func refresh(delta: float, beat: float) -> void:
	_raise = move_toward(_raise, 1.0, delta * 6.0)
	_shake = move_toward(_shake, 0.0, delta * 1.4)
	var wobble := sin(Time.get_ticks_msec() * 0.09) * _shake
	position = REST + Vector3(wobble * 0.012, (_raise - 1.0) * 0.3 + sin(beat * PI) * 0.004, 0)
	rotation = Vector3(-0.15, 0.35, wobble * 0.12)
