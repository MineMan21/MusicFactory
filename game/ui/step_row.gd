class_name StepRow
extends Control
## One machine's line of steps. Click or drag to add notes, right-click to erase.

signal edited(steps: PackedInt32Array)

const BAR_GAP := 10.0
const BEAT_GAP := 3.0

var steps := PackedInt32Array()
var steps_per_beat := 4
var steps_per_bar := 16
## Steps from here on never play, because the pattern changes first.
var last_played := 64
## Step being played, or -1.
var playhead := -1
var _painting := -1
var _from := -1


func _init() -> void:
	custom_minimum_size = Vector2(1080, 46)


func show_steps(p_steps: PackedInt32Array, p_last_played: int, p_playhead: int) -> void:
	if p_steps != steps or p_last_played != last_played or p_playhead != playhead:
		steps = p_steps.duplicate()
		last_played = p_last_played
		playhead = p_playhead
		queue_redraw()


func step_rect(step: int) -> Rect2:
	var bars := ceili(float(steps.size()) / steps_per_bar)
	var beats := ceili(float(steps.size()) / steps_per_beat)
	var width := (size.x - (bars - 1) * BAR_GAP - (beats - bars) * BEAT_GAP) / steps.size()
	var bar := step / steps_per_bar
	return Rect2(step * width + bar * BAR_GAP + (step / steps_per_beat - bar) * BEAT_GAP, 0, width - 1.5, size.y)


func _draw() -> void:
	var step := 0
	var sounding := 0
	while step < steps.size():
		var rect := step_rect(step)
		var beat := step / steps_per_beat
		var color := Color(0.90, 0.87, 0.84) if beat % 2 == 0 else Color(0.95, 0.93, 0.90)
		if step % steps_per_beat == 0:
			color = color.darkened(0.06)
		if steps[step] > 0:
			sounding = steps[step]
			color = UiStyle.NOTE
		elif sounding > 0:
			color = UiStyle.NOTE.lightened(0.35)  # The rest of a held note.
		sounding = maxi(sounding - 1, 0)
		if step == playhead:
			color = UiStyle.PLAYHEAD if steps[step] == 0 else UiStyle.NOTE.lerp(UiStyle.PLAYHEAD, 0.55)
		if step >= last_played:
			color.a = 0.3
		draw_rect(rect, color)
		if steps[step] > 0 or step == playhead:
			draw_rect(rect.grow(-1), UiStyle.INK, false, 2.0)
		step += 1
	for bar in range(1, steps.size() / steps_per_bar):
		var x := step_rect(bar * steps_per_bar).position.x - BAR_GAP / 2.0
		draw_line(Vector2(x, -3), Vector2(x, size.y + 3), UiStyle.INK, 3.0)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		_painting = -1
		if event.pressed:
			var step := _step_at(event.position.x)
			# The first step decides whether this drag adds or erases.
			_painting = 0 if event.button_index == MOUSE_BUTTON_RIGHT or steps[step] > 0 else 1
			_from = step
			_paint(step)
	elif event is InputEventMouseMotion and _painting >= 0:
		_paint(_step_at(event.position.x))


func _step_at(x: float) -> int:
	for step in steps.size():
		if x < step_rect(step).end.x + 1.5:
			return step
	return steps.size() - 1


## Fills everything since the last mouse position, so fast drags leave no gaps.
func _paint(to: int) -> void:
	var changed := steps.duplicate()
	for step in range(mini(_from, to), maxi(_from, to) + 1):
		changed[step] = _painting
	_from = to
	if changed != steps:
		steps = changed
		queue_redraw()
		edited.emit(steps.duplicate())


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED:
		_painting = -1
