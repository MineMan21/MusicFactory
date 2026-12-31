class_name SequencerRow
extends VBoxContainer
## Everything about one machine: its note, pattern, steps and traffic. The
## scanner shows one of these now, and can stack several later.

var session: Session
var machine_id: int
## Which pattern is on screen. Looking at B doesn't change what plays.
var viewing := 0

var title := UiStyle.text(20)
var notes := NoteStrip.new()
var stats := UiStyle.text(15)
var pattern_button := UiStyle.button("A", 24)
var playing := UiStyle.text(15)
var bar_count := BarCount.new()
var steps := StepRow.new()
var rest_button := UiStyle.button("", 13)

## (machine, note): so a picked note can be heard straight away.
signal note_picked(machine: Machine, note: int)


func _init(p_session: Session, p_machine_id: int) -> void:
	session = p_session
	machine_id = p_machine_id
	add_theme_constant_override("separation", 8)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 18)
	title.custom_minimum_size.x = 215
	top.add_child(title)
	top.add_child(notes)
	top.add_child(stats)
	add_child(top)

	var left := VBoxContainer.new()
	left.custom_minimum_size.x = 215
	left.add_theme_constant_override("separation", 4)
	var icon_line := HBoxContainer.new()
	icon_line.add_theme_constant_override("separation", 10)
	pattern_button.custom_minimum_size = Vector2(44, 44)
	icon_line.add_child(pattern_button)
	var beside := VBoxContainer.new()
	beside.add_theme_constant_override("separation", 1)
	beside.add_child(playing)
	beside.add_child(rest_button)
	icon_line.add_child(beside)
	left.add_child(icon_line)
	left.add_child(bar_count)
	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 18)
	bottom.add_child(left)
	steps.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	steps.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	bottom.add_child(steps)
	add_child(bottom)

	pattern_button.pressed.connect(func() -> void: viewing = (viewing + 1) % _machine().patterns.size())
	notes.picked.connect(func(note: int) -> void:
		session.request({"type": "set_note", "id": machine_id, "note": note})
		note_picked.emit(_machine(), note))
	steps.edited.connect(func(changed: PackedInt32Array) -> void: _change({"steps": changed}))
	bar_count.changed.connect(func(bars: int) -> void: _change({"bars": bars}))
	rest_button.pressed.connect(func() -> void: _change({"play_when_empty": not _machine().patterns[viewing].play_when_empty}))


func _machine() -> Machine:
	return session.world.buildings[machine_id] as Machine


func _change(changes: Dictionary) -> void:
	var pattern := _machine().patterns[viewing]
	var command := {
		"type": "set_pattern", "id": machine_id, "pattern": viewing,
		"steps": pattern.steps, "bars": pattern.bars, "play_when_empty": pattern.play_when_empty,
	}
	command.merge(changes, true)
	session.request(command)


func refresh(now: float) -> void:
	var machine := _machine()
	var clock := session.world.clock
	var pattern := machine.patterns[viewing]
	title.text = Tuning.building(machine.kind, "name")
	notes.show_note(machine.midi_note(0), machine.note)
	stats.text = "Needs %s\nIn %d   Out %d per bar      %d of %d waiting" % [
		WorldView.rate_text(machine), machine.imports.per_bar(), machine.exports.per_bar(), machine.store.size(), machine.buffer]
	var at := Pattern.locate(machine.live_patterns, floori(now), clock.steps_per_bar())
	pattern_button.text = "ABCDEFGH"[viewing]
	playing.text = "%s is playing" % "ABCDEFGH"[at.pattern]
	playing.add_theme_color_override("font_color", UiStyle.INK if at.pattern == viewing else UiStyle.PLAYHEAD.darkened(0.3))
	# Later patterns are skipped while empty, unless they're a deliberate rest.
	rest_button.visible = viewing > 0 and pattern.is_empty()
	rest_button.text = "Empty: rest" if pattern.play_when_empty else "Empty: skipped"
	bar_count.show_bars(pattern.bars)
	steps.steps_per_bar = clock.steps_per_bar()
	steps.steps_per_beat = clock.steps_per_beat
	steps.show_steps(pattern.steps, pattern.bars * clock.steps_per_bar(), at.step if at.pattern == viewing else -1)
