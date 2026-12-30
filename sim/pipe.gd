class_name Pipe
extends RefCounted
## A one-way queue of Murmurs moving along a path. Full pipes back up.
##
## Each step: advance(), then the far end calls take() for arrivals, then
## settle(), then the near end calls insert().

var id: int
var tier: int
## [building id, port index]
var from: Array
var to: Array
var path: PipePath
## Distance moved in one step, and the gap kept between Murmurs.
var stride: float
var spacing: float

## Front of the queue first. All three always have the same size.
var looks := PackedInt32Array()
var places := PackedFloat32Array()
var last_places := PackedFloat32Array()
var meter: RateMeter
## How many have ever left. Used to tell individuals apart when drawing.
var taken: int = 0


func _init(p_id: int, p_tier: int, p_from: Array, p_to: Array, p_path: PipePath, clock: WorldClock) -> void:
	id = p_id
	tier = p_tier
	from = p_from
	to = p_to
	path = p_path
	var info: Dictionary = Tuning.value("pipe", "tiers")[tier]
	stride = info.speed * clock.seconds_per_step()
	spacing = stride * clock.steps_per_bar() / info.capacity_per_bar
	meter = RateMeter.new(clock.steps_per_bar())


func advance() -> void:
	meter.next_step()
	for i in places.size():
		last_places[i] = places[i]
		places[i] += stride


func has_arrival() -> bool:
	return not places.is_empty() and places[0] >= path.length


func take() -> int:
	var look := looks[0]
	looks.remove_at(0)
	places.remove_at(0)
	last_places.remove_at(0)
	meter.add()
	taken += 1
	return look


## Lines up whatever couldn't leave.
func settle() -> void:
	var limit := path.length
	for i in places.size():
		if places[i] > limit:
			places[i] = limit
		limit = places[i] - spacing


func insert(look: int) -> bool:
	var place := stride
	if not places.is_empty():
		place = minf(stride, places[-1] - spacing)
	place = minf(place, path.length)
	if place < 0.0:
		return false
	looks.append(look)
	places.append(place)
	last_places.append(place - stride)
	return true


## True if the front of the queue is stuck at the far end.
func is_backed_up() -> bool:
	return not places.is_empty() and minf(places[0], last_places[0]) >= path.length - 0.001
