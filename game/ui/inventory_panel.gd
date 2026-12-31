class_name InventoryPanel
extends PanelContainer
## The inventory, open while Tab is held. Drag items between slots, or click one
## and then click where it goes. Pointing at a slot and pressing 1 to 9 swaps it
## with that hotbar slot.

var session: Session
var slots: Array[ItemSlot] = []
var _name := UiStyle.text(17)
var _cursor := Control.new()
## Slot the held item came from, or -1.
var _holding := -1
var _pressed_on := -1


func _init() -> void:
	add_theme_stylebox_override("panel", UiStyle.box(UiStyle.PAPER, 16))
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	var title := UiStyle.text(24)
	title.text = "Inventory"
	column.add_child(title)
	slots.resize(Inventory.SIZE)
	column.add_child(_grid(Inventory.HOTBAR, Inventory.SIZE, false))
	column.add_child(HSeparator.new())
	column.add_child(_grid(0, Inventory.HOTBAR, true))
	_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_name)
	add_child(column)
	# Follows the mouse, above everything else.
	_cursor.top_level = true
	_cursor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cursor.z_index = 10
	_cursor.draw.connect(func() -> void:
		if _holding >= 0:
			ItemSlot.draw_icon(_cursor, _items()[_holding], Rect2(-24, -24, 48, 48)))
	add_child(_cursor)
	visible = false


func open(yes: bool) -> void:
	visible = yes
	_holding = -1


func refresh(selected: int, counts: Dictionary) -> void:
	if not visible:
		return
	var over := _slot_under(get_global_mouse_position())
	for i in slots.size():
		var item := _items()[i]
		slots[i].show_item("" if i == _holding else item, 0 if i == _holding else counts.get(item, 0), i == over or i == selected)
	var hovered := _items()[over] if over >= 0 else ""
	_name.text = Tuning.item_name(hovered) if hovered else "Drag items to move them"
	_cursor.global_position = get_global_mouse_position()
	_cursor.queue_redraw()


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		var slot := _slot_under(event.position)
		if event.pressed:
			if _holding >= 0:
				_drop(slot)
			elif slot >= 0 and _items()[slot]:
				_holding = slot
				_pressed_on = slot
		elif _holding >= 0 and slot != _pressed_on:
			_drop(slot)
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and event.keycode >= KEY_1 and event.keycode <= KEY_9:
		var over := _slot_under(get_global_mouse_position())
		if over >= 0:
			session.request({"type": "move_item", "from": over, "to": event.keycode - KEY_1})
		get_viewport().set_input_as_handled()


func _drop(slot: int) -> void:
	if slot >= 0 and slot != _holding:
		session.request({"type": "move_item", "from": _holding, "to": slot})
	_holding = -1


func _items() -> Array[String]:
	return session.inventory().slots


func _slot_under(at: Vector2) -> int:
	for i in slots.size():
		if slots[i].get_global_rect().has_point(at):
			return i
	return -1


func _grid(from: int, to: int, keys: bool) -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = Inventory.HOTBAR
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	for i in range(from, to):
		slots[i] = ItemSlot.new(str(i + 1) if keys else "")
		grid.add_child(slots[i])
	return grid
