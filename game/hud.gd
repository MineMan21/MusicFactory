class_name Hud
extends CanvasLayer
## Everything drawn on the screen: hotbar, crosshair, prompts and messages.

const INK := Color(0.27, 0.24, 0.33)
const PAPER := Color(1.0, 0.98, 0.92, 0.88)
const PICKED := Color(1.0, 0.88, 0.5, 0.95)
const SLOTS: Array[String] = ["Hands", "Build tool"]

var _slots: Array[PanelContainer] = []
var _choices := HBoxContainer.new()
var _prompt := _text(20, true)
var _message := _text(22, true)
var _carried := _text(20)
var _stats := _text(16)
var _help: PanelContainer
var _message_left := 0.0


func _ready() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	var cross := _text(30, true)
	cross.text = "+"
	_pin(root, cross, Vector2(0.5, 0.5))
	_pin(root, _prompt, Vector2(0.5, 0.57))
	_pin(root, _message, Vector2(0.5, 0.2))

	var bottom := VBoxContainer.new()
	bottom.alignment = BoxContainer.ALIGNMENT_END
	bottom.add_theme_constant_override("separation", 10)
	_choices.alignment = BoxContainer.ALIGNMENT_CENTER
	bottom.add_child(_choices)
	var bar := HBoxContainer.new()
	bar.alignment = BoxContainer.ALIGNMENT_CENTER
	for i in SLOTS.size():
		var slot := _card("%d  %s" % [i + 1, SLOTS[i]])
		_slots.append(slot)
		bar.add_child(slot)
	bottom.add_child(bar)
	_pin(root, bottom, Vector2(0.5, 1.0), Vector2(0, -18))

	var carried_card := _card("")
	carried_card.get_child(0).queue_free()
	carried_card.add_child(_carried)
	_pin(root, carried_card, Vector2(1.0, 1.0), Vector2(-18, -18))
	_pin(root, _stats, Vector2(1.0, 0.0), Vector2(-18, 14))
	_stats.visible = false

	_help = _card(Controls.HELP)
	_help.get_child(0).add_theme_font_size_override("font_size", 15)
	_pin(root, _help, Vector2.ZERO, Vector2(18, 14))


func _process(delta: float) -> void:
	_message_left -= delta
	_message.modulate.a = clampf(_message_left * 2.0, 0.0, 1.0)


func toggle_help() -> void:
	_help.visible = not _help.visible


func toggle_stats() -> void:
	_stats.visible = not _stats.visible


func say(text: String, seconds := 2.0) -> void:
	_message.text = text
	_message_left = seconds


func refresh(slot: int, tool: BuildTool, carried: int, prompt: String, stats: String) -> void:
	for i in _slots.size():
		_paint(_slots[i], i == slot)
	_choices.visible = tool.active
	if _choices.get_child_count() == 0:
		for kind in tool.choices:
			_choices.add_child(_card(tool.label(kind)))
	for i in tool.choices.size():
		_paint(_choices.get_child(i), i == tool.choice)
	_carried.text = "Carrying %d %s" % [carried, Tuning.creatures(carried)]
	_prompt.text = prompt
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
	var grow := [Control.GROW_DIRECTION_END, Control.GROW_DIRECTION_BOTH, Control.GROW_DIRECTION_BEGIN]
	node.grow_horizontal = grow[roundi(corner.x * 2)]
	node.grow_vertical = grow[roundi(corner.y * 2)] if corner.y in [0.0, 0.5, 1.0] else Control.GROW_DIRECTION_BOTH


func _text(size: int, outlined := false) -> Label:
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", INK)
	if outlined:
		label.add_theme_color_override("font_outline_color", Color(1, 0.98, 0.92))
		label.add_theme_constant_override("outline_size", 8)
	return label


func _card(text: String) -> PanelContainer:
	var card := PanelContainer.new()
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.set_corner_radius_all(12)
	style.set_border_width_all(3)
	style.border_color = INK
	style.content_margin_left = 16
	style.content_margin_right = 16
	style.content_margin_top = 8
	style.content_margin_bottom = 8
	card.add_theme_stylebox_override("panel", style)
	_paint(card, false)
	var label := _text(18)
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	card.add_child(label)
	return card


func _paint(card: PanelContainer, picked: bool) -> void:
	var style: StyleBoxFlat = card.get_theme_stylebox("panel")
	style.bg_color = PICKED if picked else PAPER
