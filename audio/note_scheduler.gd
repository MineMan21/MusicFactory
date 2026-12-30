class_name NoteScheduler
extends RefCounted
## Announces each step early, so its notes reach the mixer before they're due.
## Slow or uneven game frames only change how early that is, never the timing.

## (step, frame): schedule this step's notes to start at this audio frame.
signal step_due(step: int, frame: int)

var clock: WorldClock
var lookahead_frames: int
var next_step: int
## Steps lost because the game froze for longer than the lookahead.
var missed_steps: int = 0


func _init(p_clock: WorldClock, lookahead_seconds: float) -> void:
	clock = p_clock
	lookahead_frames = roundi(lookahead_seconds * clock.mix_rate)
	next_step = clock.anchor_step


## Call every game frame with the mixer's current frame.
func update(frames_mixed: int) -> void:
	while clock.frame_at_step(next_step) < frames_mixed + lookahead_frames:
		var frame := clock.frame_at_step(next_step)
		if frame < frames_mixed:
			# Skip it: playing it late would break the rhythm.
			missed_steps += 1
		else:
			step_due.emit(next_step, frame)
		next_step += 1
