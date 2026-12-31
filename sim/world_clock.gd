class_name WorldClock
extends RefCounted
## The one master clock. It turns audio frames into steps, beats and bars.
##
## It holds no running count of its own: every answer is worked out from the
## anchor, so it can't drift and has nothing to do with the game's frame rate.
## A later tempo change only needs a new anchor.

var mix_rate: int
var bpm: float
var beats_per_bar: int
var steps_per_beat: int
## The audio frame where [member anchor_step] happens.
var anchor_frame: int = 0
var anchor_step: int = 0


func _init(p_mix_rate: int, p_bpm := 120.0, p_beats_per_bar := 4, p_steps_per_beat := 4) -> void:
	assert(p_mix_rate > 0 and p_bpm > 0.0)
	mix_rate = p_mix_rate
	bpm = p_bpm
	beats_per_bar = p_beats_per_bar
	steps_per_beat = p_steps_per_beat


func steps_per_bar() -> int:
	return beats_per_bar * steps_per_beat


func frames_per_step() -> float:
	return 60.0 * mix_rate / (bpm * steps_per_beat)


func seconds_per_step() -> float:
	return 60.0 / (bpm * steps_per_beat)


## The audio frame a step starts on, to the nearest frame.
func frame_at_step(step: int) -> int:
	return anchor_frame + roundi((step - anchor_step) * frames_per_step())


## The step sounding at an audio frame. Exact on step boundaries.
func step_at_frame(frame: int) -> int:
	var step := anchor_step + floori((frame - anchor_frame) / frames_per_step())
	return step + 1 if frame >= frame_at_step(step + 1) else step


## Position in steps with a fraction, for playheads and animation.
func position_at_frame(frame: float) -> float:
	return anchor_step + (frame - anchor_frame) / frames_per_step()


func bar_of_step(step: int) -> int:
	return floori(float(step) / steps_per_bar())


## The first step of the next bar, which is when edits take effect.
func next_bar_step(step: int) -> int:
	return (bar_of_step(step) + 1) * steps_per_bar()


## Carries on from a position when the sound device's rate changes.
func rebase(position: float, frame: int, new_mix_rate: int) -> void:
	mix_rate = new_mix_rate
	anchor_step = floori(position)
	anchor_frame = frame - roundi((position - anchor_step) * frames_per_step())
