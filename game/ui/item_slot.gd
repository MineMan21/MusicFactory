class_name ItemSlot
extends Control
## One square of the hotbar or inventory.

var item := ""
var count := 0
## The key that picks it, or "".
var key := ""
var picked := false


func _init(p_key := "") -> void:
	key = p_key
	custom_minimum_size = Vector2(62, 62)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func show_item(p_item: String, p_count: int, p_picked: bool) -> void:
	if p_item != item or p_count != count or p_picked != picked:
		item = p_item
		count = p_count
		picked = p_picked
		queue_redraw()


func _draw() -> void:
	var font := get_theme_default_font()
	draw_style_box(UiStyle.box(UiStyle.PICKED if picked else UiStyle.PAPER, 0, 10, 4 if picked else 2), Rect2(Vector2.ZERO, size))
	draw_icon(self, item, Rect2(Vector2(9, 9), size - Vector2(18, 18)))
	if key:
		draw_string(font, Vector2(7, 17), key, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(UiStyle.INK, 0.6))
	if count > 0:
		draw_string_outline(font, Vector2(4, size.y - 7), str(count), HORIZONTAL_ALIGNMENT_RIGHT, size.x - 10, 16, 6, Color.WHITE)
		draw_string(font, Vector2(4, size.y - 7), str(count), HORIZONTAL_ALIGNMENT_RIGHT, size.x - 10, 16, UiStyle.INK)


static func draw_icon(on: Control, id: String, rect: Rect2) -> void:
	if id.is_empty():
		return
	var icon := UiStyle.icon(id)
	if icon:
		on.draw_texture_rect(icon, rect, false)
	else:
		on.draw_string(on.get_theme_default_font(), rect.position + Vector2(0, rect.size.y * 0.6), id, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, 10, UiStyle.INK)
