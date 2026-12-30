class_name RateMeter
extends RefCounted
## Counts Murmurs over the last full bar.

var _steps: PackedInt32Array
var _at: int = 0


func _init(steps_per_bar := 16) -> void:
	_steps.resize(steps_per_bar)


func next_step() -> void:
	_at = (_at + 1) % _steps.size()
	_steps[_at] = 0


func add(count := 1) -> void:
	_steps[_at] += count


func per_bar() -> int:
	var total := 0
	for count in _steps:
		total += count
	return total
