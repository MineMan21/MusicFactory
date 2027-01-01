class_name Pipe
extends RefCounted
## A one-way queue of Murmurs moving along a path. Full pipes back up.
##
## The queue itself is a PipeQueue, in native/, where a Murmur is only a colour and a
## distance. That's what lets thousands of them move at once.
##
## Each step: advance(), then the far end calls take() for arrivals, then
## settle(), then the near end calls insert().

var id: int
var tier: int
## [building id, port index]
var from: Array
var to: Array
var path: PipePath
var queue := PipeQueue.new()
## The gap kept between Murmurs.
var spacing: float
var meter: RateMeter


func _init(p_id: int, p_tier: int, p_from: Array, p_to: Array, p_path: PipePath, clock: WorldClock) -> void:
	id = p_id
	tier = p_tier
	from = p_from
	to = p_to
	path = p_path
	var info: Dictionary = Tuning.value("pipe", "tiers")[tier]
	var stride: float = info.speed * clock.seconds_per_step()
	spacing = stride * clock.steps_per_bar() / info.capacity_per_bar
	queue.setup(stride, spacing, path.points, path.distances)
	meter = RateMeter.new(clock.steps_per_bar())


func advance() -> void:
	meter.next_step()
	queue.advance()


func has_arrival() -> bool:
	return queue.has_arrival()


## The look of whoever is at the front, or -1.
func front_look() -> int:
	return queue.front_look()


func take() -> int:
	meter.add()
	return queue.take()


## Lines up whatever couldn't leave.
func settle() -> void:
	queue.settle()


func insert(look: int) -> bool:
	return queue.insert(look)


func size() -> int:
	return queue.size()


## Front of the queue first.
func looks() -> PackedInt32Array:
	return queue.get_looks()


## True if the front of the queue is stuck at the far end.
func is_backed_up() -> bool:
	return queue.is_backed_up()
