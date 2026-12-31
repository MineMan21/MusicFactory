class_name HeldItem
extends Node3D
## The item in the player's hand, and the scanner's rattle.

const REST := Vector3(0.34, -0.36, -0.62)

var _models := {}
var _held := ""
var _raise := 0.0
var _shake := 0.0
var _rattle := AudioStreamPlayer.new()


func _init() -> void:
	position = REST
	scale = Vector3.ONE * 0.75
	if ResourceLoader.exists("res://assets/sounds/scanner.wav"):
		_rattle.stream = load("res://assets/sounds/scanner.wav")
	_rattle.volume_db = -14.0
	add_child(_rattle)


func hold(item: String) -> void:
	if item == _held:
		return
	_held = item
	_raise = 0.0
	if item and Tuning.item(item, "held") and not _models.has(item):
		var model := ModelLibrary.instance(item)
		model.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(model)
		_models[item] = model
	for id: String in _models:
		_models[id].visible = id == item


## The vibraslap's rattle, for when the scanner is used.
func rattle() -> void:
	_shake = 1.0
	_rattle.play()


func refresh(delta: float, beat: float) -> void:
	_raise = move_toward(_raise, 1.0, delta * 6.0)
	_shake = move_toward(_shake, 0.0, delta * 1.4)
	var wobble := sin(Time.get_ticks_msec() * 0.09) * _shake
	position = REST + Vector3(wobble * 0.012, (_raise - 1.0) * 0.3 + sin(beat * PI) * 0.004, 0)
	rotation = Vector3(-0.15, 0.35, wobble * 0.12)
