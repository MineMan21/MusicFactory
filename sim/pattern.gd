class_name Pattern
extends RefCounted
## One line of steps, and how many bars it plays before the next pattern's turn.

## Length of the note starting on each step, in steps. 0 means no note.
var steps := PackedInt32Array()
var bars: int
## Play it even if it's empty, as a deliberate rest.
var play_when_empty := false


func _init(length: int, p_bars: int) -> void:
	steps.resize(length)
	bars = p_bars


func copy() -> Pattern:
	var made := Pattern.new(0, bars)
	made.steps = steps.duplicate()
	made.play_when_empty = play_when_empty
	return made


func is_empty() -> bool:
	return steps.count(0) == steps.size()


## Which pattern plays at a world step, and where in it: {"pattern", "step"}.
## Worked out from the world's bar count alone, so machines with the same
## settings always agree, whenever they were built.
static func locate(patterns: Array[Pattern], world_step: int, steps_per_bar: int) -> Dictionary:
	var bar := posmod(floori(float(world_step) / steps_per_bar), cycle_bars(patterns))
	var index := 0
	for i in patterns.size():
		if not _takes_turns(patterns, i):
			continue
		index = i
		if bar < patterns[i].bars:
			break
		bar -= patterns[i].bars
	var step := bar * steps_per_bar + posmod(world_step, steps_per_bar)
	return {"pattern": index, "step": step % patterns[index].steps.size()}


## Bars until everything repeats.
static func cycle_bars(patterns: Array[Pattern]) -> int:
	var total := 0
	for i in patterns.size():
		if _takes_turns(patterns, i):
			total += patterns[i].bars
	return total


## Notes per bar: {"average": float, "peak": int}.
static func demand(patterns: Array[Pattern], steps_per_bar: int) -> Dictionary:
	var total := 0
	var peak := 0
	var cycle := cycle_bars(patterns)
	for bar in cycle:
		var count := 0
		for i in steps_per_bar:
			var at := locate(patterns, bar * steps_per_bar + i, steps_per_bar)
			count += int(patterns[at.pattern].steps[at.step] > 0)
		total += count
		peak = maxi(peak, count)
	return {"average": float(total) / cycle, "peak": peak}


## PART 3 DEFAULT: later patterns stay out of the cycle until they have a note,
## so looking at an empty B never silences a machine.
static func _takes_turns(patterns: Array[Pattern], index: int) -> bool:
	return index == 0 or patterns[index].play_when_empty or not patterns[index].is_empty()
