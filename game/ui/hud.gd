class_name Hud
extends CanvasLayer
## Everything drawn on the screen: hotbar, crosshair, panels and messages.

var scanner := ScannerPanel.new()
var inventory := InventoryPanel.new()

var _slots: Array[ItemSlot] = []
var _bar := HBoxContainer.new()
var _wants_help := true
var _choices := HBoxContainer.new()
var _held_name := UiStyle.text(18, true)
var _cross := UiStyle.text(30, true)
var _prompt := UiStyle.text(20, true)
var _message := UiStyle.text(22, true)
var _stats := UiStyle.text(16)
var _goal := UiStyle.card()
var _goal_text := UiStyle.text(24)
var _help := UiStyle.card()
var _message_left := 0.0
var _name_left := 0.0
var _last_held := ""


func start(session: Session) -> void:
	scanner.session = session
	inventory.session = session


func _ready() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	_cross.text = "+"
	_pin(root, _cross, Vector2(0.5, 0.5))
	_pin(root, _prompt, Vector2(0.5, 0.57))
	_pin(root, _message, Vector2(0.5, 0.2))

	var bottom := VBoxContainer.new()
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom.alignment = BoxContainer.ALIGNMENT_END
	bottom.add_theme_constant_override("separation", 10)
	scanner.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	bottom.add_child(scanner)
	_choices.alignment = BoxContainer.ALIGNMENT_CENTER
	bottom.add_child(_choices)
	bottom.add_child(_held_name)
	_bar.alignment = BoxContainer.ALIGNMENT_CENTER
	_bar.add_theme_constant_override("separation", 6)
	for i in Inventory.HOTBAR:
		_slots.append(ItemSlot.new(str(i + 1)))
		_bar.add_child(_slots[i])
	bottom.add_child(_bar)
	_pin(root, bottom, Vector2(0.5, 1.0), Vector2(0, -14))

	_goal.add_child(_goal_text)
	_pin(root, _goal, Vector2(0.5, 0.0), Vector2(0, 14))
	_pin(root, _stats, Vector2(1.0, 0.0), Vector2(-18, 14))
	_stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_stats.visible = false
	var help_text := UiStyle.text(15)
	help_text.text = Controls.HELP
	_help.add_child(help_text)
	_pin(root, _help, Vector2.ZERO, Vector2(18, 14))
	_pin(root, inventory, Vector2(0.5, 0.45))


func _process(delta: float) -> void:
	_message_left -= delta
	_message.modulate.a = clampf(_message_left * 2.0, 0.0, 1.0)
	_name_left -= delta
	_held_name.modulate.a = clampf(_name_left * 2.0, 0.0, 1.0)


func toggle_help() -> void:
	_wants_help = not _wants_help


func toggle_stats() -> void:
	_stats.visible = not _stats.visible


func say(text: String, seconds := 2.0) -> void:
	_message.text = text
	_message_left = seconds


## "" hides it.
func show_goal(text: String) -> void:
	_goal.visible = text != ""
	if _goal_text.text != text:
		_goal_text.text = text
		_goal.reset_size()


func refresh(items: Array[String], counts: Dictionary, selected: int, tool: BuildTool, prompt: String, stats: String) -> void:
	for i in _slots.size():
		_slots[i].show_item(items[i], counts.get(items[i], 0), i == selected)
	if items[selected] != _last_held:
		_last_held = items[selected]
		_held_name.text = Tuning.item_name(_last_held) if _last_held else ""
		_name_left = 1.8
	inventory.refresh(selected, counts)
	_choices.visible = tool.active
	if _choices.get_child_count() == 0:
		for kind in tool.choices:
			var choice := UiStyle.card()
			var label := UiStyle.text(17)
			label.text = tool.label(kind)
			choice.add_child(label)
			_choices.add_child(choice)
	for i in tool.choices.size():
		UiStyle.paint(_choices.get_child(i), i == tool.choice)
	_prompt.text = prompt
	_prompt.visible = not inventory.visible
	_cross.visible = not inventory.visible
	# The inventory shows the hotbar itself.
	_bar.modulate.a = 0.0 if inventory.visible else 1.0
	_help.visible = _wants_help and not inventory.visible
	_stats.text = stats


func _pin(root: Control, node: Control, corner: Vector2, offset := Vector2.ZERO) -> void:
	root.add_child(node)
	node.anchor_left = corner.x
	node.anchor_right = corner.x
	node.anchor_top = corner.y
	node.anchor_bottom = corner.y
	node.offset_left = offset.x
	node.offset_right = offset.x
	node.offset_top = offset.y
	node.offset_bottom = offset.y
	var grow := func(at: float) -> Control.GrowDirection:
		return Control.GROW_DIRECTION_END if at == 0.0 else Control.GROW_DIRECTION_BEGIN if at == 1.0 else Control.GROW_DIRECTION_BOTH
	node.grow_horizontal = grow.call(corner.x)
	node.grow_vertical = grow.call(corner.y)
