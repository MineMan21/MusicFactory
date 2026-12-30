class_name MurmurView
extends MultiMeshInstance3D
## Draws every visible Murmur in one go. It only reads the world: where a Murmur
## is comes from the simulation, and this adds the wobbling and bouncing.

const MOST := 4096
const NEST_SHOWN := 36
const BIN_SHOWN := 70
const FLIGHT_STEPS := 5.0

var world: World
var colors: Array[Color] = []
var _used := 0
var _beat := 0.0
## Murmurs flying from a nest to a vacuum: {from, to, look, start}
var _flights: Array[Dictionary] = []


func _init() -> void:
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = ModelLibrary.mesh("murmur")
	multimesh.instance_count = MOST
	multimesh.visible_instance_count = 0
	var material: StandardMaterial3D = ModelLibrary.material("murmur").duplicate()
	material.vertex_color_use_as_albedo = true
	material_override = material
	custom_aabb = AABB(Vector3.ONE * -500, Vector3.ONE * 1000)
	var greys: int = Tuning.value("world", "grey_looks")
	for i in greys:
		colors.append(Color.from_hsv(0.7, 0.04, lerpf(0.55, 1.0, float(i) / (greys - 1))))
	var bright: int = Tuning.value("world", "color_looks")
	for i in bright:
		colors.append(Color.from_hsv(float(i) / bright, 0.55, 1.0))


func fly(from: Vector3, to: Vector3, look: int, start: float) -> void:
	_flights.append({"from": from, "to": to, "look": look, "start": start})


## position: the time being shown, in steps. fraction: how far between the last
## two simulated steps.
func refresh(position_in_steps: float, fraction: float) -> void:
	_used = 0
	_beat = position_in_steps / world.clock.steps_per_beat
	for pipe: Pipe in world.pipes.values():
		_draw_pipe(pipe, fraction)
	for building: Building in world.buildings.values():
		if building is Nest:
			_draw_nest(building)
		elif building.kind == "bin":
			_draw_pile(building)
	_draw_flights(position_in_steps)
	multimesh.visible_instance_count = _used


func _draw_pipe(pipe: Pipe, fraction: float) -> void:
	for i in pipe.places.size():
		var place := lerpf(pipe.last_places[i], pipe.places[i], fraction)
		if place < 0.0:
			continue
		# Each one keeps its own spot across the pipe for the whole trip.
		var serial := pipe.taken + i
		var angle := serial * 2.4
		var forward := pipe.path.direction_at(place)
		var side := forward.cross(Vector3.UP).normalized()
		var hop := absf(sin((_beat + serial * 0.13) * PI)) * 0.05
		var at := pipe.path.position_at(place) + side * cos(angle) * 0.08 + Vector3.UP * (sin(angle) * 0.05 + hop - 0.03)
		_add(at, forward, 1.0, pipe.looks[i])


func _draw_nest(nest: Nest) -> void:
	var shown := mini(nest.count + nest.hand_only, NEST_SHOWN)
	for i in shown:
		var angle := i * 2.39996
		var radius := 0.95 * sqrt((i + 0.5) / NEST_SHOWN)
		var out := Vector3(sin(angle), 0, cos(angle))
		var hop := absf(sin((_beat + (i % 4) * 0.25) * PI)) * 0.12
		_add(nest.pos + out * radius + Vector3.UP * (0.7 + radius * radius * 0.45 + hop), out, 1.0, i % int(Tuning.value("world", "grey_looks")))


func _draw_pile(bin: Building) -> void:
	var first := maxi(0, bin.store.size() - BIN_SHOWN)
	for i in range(first, bin.store.size()):
		var n := i - first
		var layer := n / 14
		var angle := n * 2.39996
		var out := Vector3(sin(angle), 0, cos(angle))
		var hop := absf(sin((_beat + (n % 3) * 0.33) * PI)) * 0.06
		_add(bin.pos + out * 0.58 * sqrt((n % 14 + 0.5) / 14.0) + Vector3.UP * (0.55 + layer * 0.2 + hop), out, 1.0, bin.store[i])


func _draw_flights(now: float) -> void:
	_flights = _flights.filter(func(f: Dictionary) -> bool: return now < f.start + FLIGHT_STEPS)
	for flight in _flights:
		var t := clampf((now - flight.start) / FLIGHT_STEPS, 0.0, 1.0)
		var at: Vector3 = flight.from.lerp(flight.to, t * t) + Vector3.UP * sin(t * PI) * 0.4
		_add(at, flight.to - flight.from, 1.0 - t * 0.4, flight.look)


func _add(at: Vector3, facing: Vector3, size: float, look: int) -> void:
	if _used >= MOST:
		return
	# Squash and stretch on the beat. Models face +Z.
	var bounce := sin(_beat * TAU + look) * 0.08
	facing.y = 0.0
	var z := facing.normalized() if facing.length_squared() > 0.0001 else Vector3.BACK
	var basis := Basis(Vector3.UP.cross(z) * (1.0 - bounce), Vector3.UP * (1.0 + bounce), z * (1.0 - bounce)).scaled(Vector3.ONE * size)
	multimesh.set_instance_transform(_used, Transform3D(basis, at))
	multimesh.set_instance_color(_used, colors[look])
	_used += 1
