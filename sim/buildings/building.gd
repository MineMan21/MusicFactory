class_name Building
extends RefCounted
## Anything standing in the world. Each kind overrides what it needs.

var id: int
var kind: String
var pos: Vector3
var yaw: float
## Pipe id at each port, or 0.
var pipes: Array[int] = []
## Murmurs inside, by look.
var store: Array[int] = []
var buffer: int
var _next_in: int = 0
var _next_out: int = 0


static func create(p_kind: String) -> Building:
	var building: Building
	match Tuning.building(p_kind, "role", p_kind):
		"nest": building = Nest.new()
		"vacuum": building = Vacuum.new()
		"vat": building = Vat.new()
		"machine": building = Machine.new()
		_: building = Building.new()
	building.kind = p_kind
	building.buffer = Tuning.building(p_kind, "buffer", 0)
	building.pipes.resize(ports_of(p_kind).size())
	return building


static func ports_of(p_kind: String) -> Array:
	return Tuning.building(p_kind, "ports")


func port_position(port: int) -> Vector3:
	return pos + ports_of(kind)[port].pos.rotated(Vector3.UP, yaw)


func port_direction(port: int) -> Vector3:
	return ports_of(kind)[port].dir.rotated(Vector3.UP, yaw)


## Every Murmur inside, wherever it is.
func contents() -> Array[int]:
	return store


func can_accept(_world: World, _look: int) -> bool:
	return store.size() < buffer


func accept(_world: World, look: int) -> void:
	store.append(look)


## Takes arrivals from incoming pipes in turn, so joined pipes share fairly.
func pull(world: World) -> void:
	var misses := 0
	while misses < pipes.size():
		var pipe: Pipe = world.pipes.get(pipes[_next_in])
		if pipe and pipe.to[0] == id and pipe.has_arrival() and can_accept(world, pipe.front_look()):
			accept(world, pipe.take())
			misses = 0
		else:
			misses += 1
		_next_in = (_next_in + 1) % pipes.size()


## Sends stored Murmurs out, one per outgoing pipe in turn. Returns how many left.
func push(world: World) -> int:
	var sent := 0
	var misses := 0
	while not store.is_empty() and misses < pipes.size():
		var pipe: Pipe = world.pipes.get(pipes[_next_out])
		if pipe and pipe.from[0] == id and pipe.insert(store[0]):
			store.remove_at(0)
			sent += 1
			misses = 0
		else:
			misses += 1
		_next_out = (_next_out + 1) % pipes.size()
	return sent


func tick(world: World) -> void:
	push(world)
