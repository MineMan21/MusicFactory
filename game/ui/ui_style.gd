class_name UiStyle
extends RefCounted
## The look shared by everything on screen.

const INK := Color(0.27, 0.24, 0.33)
const PAPER := Color(1.0, 0.98, 0.92, 0.93)
const PICKED := Color(1.0, 0.88, 0.5, 0.97)
const NOTE := Color(1.0, 0.62, 0.72)
const PLAYHEAD := Color(0.35, 0.72, 0.95)


## Kept here, because drawing needs the picture to stay loaded.
static var _icons := {}


static func text(size: int, outlined := false) -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", INK)
	if outlined:
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.add_theme_color_override("font_outline_color", Color(1, 0.98, 0.92))
		label.add_theme_constant_override("outline_size", 8)
	return label


static func box(color: Color, margin := 8, radius := 12, border := 3) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.border_color = INK
	style.set_corner_radius_all(radius)
	style.set_border_width_all(border)
	style.set_content_margin_all(margin)
	style.content_margin_left = margin * 2
	style.content_margin_right = margin * 2
	return style


static func card() -> PanelContainer:
	var made := PanelContainer.new()
	made.mouse_filter = Control.MOUSE_FILTER_IGNORE
	made.add_theme_stylebox_override("panel", box(PAPER))
	return made


static func paint(made: PanelContainer, picked: bool) -> void:
	made.get_theme_stylebox("panel").bg_color = PICKED if picked else PAPER


static func button(label: String, size := 18) -> Button:
	var made := Button.new()
	made.text = label
	made.focus_mode = Control.FOCUS_NONE
	made.add_theme_font_size_override("font_size", size)
	for state: String in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
		made.add_theme_color_override(state, INK)
	made.add_theme_stylebox_override("normal", box(Color.WHITE, 3, 8, 2))
	made.add_theme_stylebox_override("hover", box(PICKED, 3, 8, 2))
	made.add_theme_stylebox_override("pressed", box(NOTE, 3, 8, 2))
	return made


## Placeholder icons can be replaced by swapping assets/icons/<id>.png.
static func icon(item: String) -> Texture2D:
	if not _icons.has(item):
		var path := "res://assets/icons/%s.png" % item
		_icons[item] = load(path) if ResourceLoader.exists(path) else null
	return _icons[item]
