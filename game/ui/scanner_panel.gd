class_name ScannerPanel
extends PanelContainer
## What the scanner shows about whatever it's pointed at. Instruments get a
## sequencer, and everything else gets a few lines of text.

signal note_picked(machine: Machine, note: int)

var session: Session
var rows: Array[SequencerRow] = []
var _list := VBoxContainer.new()
var _text := UiStyle.text(19)
var _hint := UiStyle.text(15)


func _init() -> void:
	add_theme_stylebox_override("panel", UiStyle.box(UiStyle.PAPER, 12))
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_text)
	column.add_child(_list)
	column.add_child(_hint)
	add_child(column)
	visible = false


## Shows one or more machines, one row each.
func show_machines(ids: Array[int]) -> void:
	if ids == Array(rows.map(func(row: SequencerRow) -> int: return row.machine_id), TYPE_INT, "", null):
		return
	for row in rows:
		row.queue_free()
		_list.remove_child(row)
	rows.clear()
	for id in ids:
		var row := SequencerRow.new(session, id)
		row.note_picked.connect(note_picked.emit)
		rows.append(row)
		_list.add_child(row)


## text is used for anything that isn't an instrument.
func refresh(ids: Array[int], text: String, editing: bool, now: float) -> void:
	show_machines(ids)
	visible = not ids.is_empty() or not text.is_empty()
	_text.visible = ids.is_empty()
	_list.visible = not ids.is_empty()
	_hint.visible = not ids.is_empty()
	_text.text = text
	reset_size()
	if ids.is_empty():
		return
	for row in rows:
		row.refresh(now)
	var editor: int = session.world.buildings[ids[0]].editor
	if editor and editor != session.local_player:
		_hint.text = "Someone else is editing this"
	elif editing:
		_hint.text = "Click or drag to add notes. Right-click erases. Let go of Q when you're done."
	else:
		_hint.text = "Hold Q  edit        C  copy        V  paste"
	var problem: String = session.world.buildings[ids[0]].status(session.world)
	if problem:
		_hint.text = "%s!        %s" % [problem, _hint.text]
