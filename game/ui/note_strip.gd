class_name NoteStrip
extends Control
## The machine's 12 notes as little piano keys.

signal picked(note: int)

var lowest := 57
var note := 0


func _init() -> void:
	custom_minimum_size = Vector2(12 * 46, 34)


func show_note(p_lowest: int, p_note: int) -> void:
	if p_lowest != lowest or p_note != note:
		lowest = p_lowest
		note = p_note
		queue_redraw()


func key_rect(index: int) -> Rect2:
	var width := size.x / 12.0
	return Rect2(index * width, 0, width - 3.0, size.y)


func _draw() -> void:
	var font := get_theme_default_font()
	for i in 12:
		var label := NoteNames.of(lowest + i)
		var dark := label.contains("#")
		var color := Color(0.45, 0.41, 0.53) if dark else Color.WHITE
		if i == note:
			color = UiStyle.NOTE
		draw_style_box(UiStyle.box(color, 0, 6, 2), key_rect(i))
		var ink := Color.WHITE if dark and i != note else UiStyle.INK
		draw_string(font, Vector2(key_rect(i).position.x, size.y * 0.68), label, HORIZONTAL_ALIGNMENT_CENTER, key_rect(i).size.x, 15, ink)


func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.pressed):
		return
	match event.button_index:
		MOUSE_BUTTON_LEFT: picked.emit(clampi(int(event.position.x / size.x * 12.0), 0, 11))
		MOUSE_BUTTON_WHEEL_UP: picked.emit(mini(note + 1, 11))
		MOUSE_BUTTON_WHEEL_DOWN: picked.emit(maxi(note - 1, 0))
