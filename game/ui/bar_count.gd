class_name BarCount
extends HBoxContainer
## "Change in 4 Bars". Use the buttons or the wheel, or point at it and type.

signal changed(bars: int)

const MOST := 99
const TYPING_SECONDS := 1.0

var bars := 4
var _number := UiStyle.button("4")
var _typed := ""
var _typed_at := 0


func _init() -> void:
	add_theme_constant_override("separation", 3)
	var before := UiStyle.text(15)
	before.text = "Change in"
	add_child(before)
	var less := UiStyle.button("-", 15)
	less.pressed.connect(func() -> void: _set_bars(bars - 1))
	add_child(less)
	_number.custom_minimum_size.x = 44
	add_child(_number)
	var more := UiStyle.button("+", 15)
	more.pressed.connect(func() -> void: _set_bars(bars + 1))
	add_child(more)
	var after := UiStyle.text(15)
	after.text = "Bars"
	add_child(after)
	_number.gui_input.connect(_on_number_input)


func show_bars(value: int) -> void:
	bars = value
	_number.text = str(value)


func _set_bars(value: int) -> void:
	value = clampi(value, 1, MOST)
	if value != bars:
		show_bars(value)
		changed.emit(value)


func _on_number_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_set_bars(bars + 1)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_set_bars(bars - 1)


func _input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo) or not is_visible_in_tree():
		return
	if Input.mouse_mode != Input.MOUSE_MODE_VISIBLE or not get_global_rect().has_point(get_global_mouse_position()):
		return
	var digit := -1
	if event.keycode >= KEY_0 and event.keycode <= KEY_9:
		digit = event.keycode - KEY_0
	elif event.keycode >= KEY_KP_0 and event.keycode <= KEY_KP_9:
		digit = event.keycode - KEY_KP_0
	if digit < 0:
		return
	var now := Time.get_ticks_msec()
	if now - _typed_at > TYPING_SECONDS * 1000.0 or _typed.length() >= 2:
		_typed = ""
	_typed_at = now
	_typed += str(digit)
	_set_bars(_typed.to_int())
	get_viewport().set_input_as_handled()
