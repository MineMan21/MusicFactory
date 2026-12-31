class_name MurmurView
extends MultiMeshInstance3D
## Draws every visible Murmur in one go. It only reads the world: where a Murmur
## is comes from the simulation, and this adds the wobbling and bouncing.

const MOST := 4096
const NEST_SHOWN := 36
const BIN_SHOWN := 70
const FLIGHT_STEPS := 5.0
## The vat's party: how many are drawn when it's full, and how many per layer.
const VAT_SHOWN := 240
const VAT_LAYER := 40
const VAT_JOIN_STEPS := 7.0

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
		elif building is Machine:
			_draw_machine(building, position_in_steps)
		elif building is Vat:
			_draw_vat(building, position_in_steps)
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
		var hop := absf(sin((_beat + serial * 0.13) * PI)) * (0.05 if world.is_grey(pipe.looks[i]) else 0.1)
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


## Everyone hops and circles on the beat. Newcomers dive in from their pipe.
func _draw_vat(vat: Vat, now: float) -> void:
	if vat.is_goal_hidden(world) and now < vat.show_start + Vat.RAISED:
		return
	var place := Transform3D(Basis(Vector3.UP, vat.yaw), vat.pos)
	var settled := vat.store.size()
	while settled > 0 and now - vat.joined[settled - 1] < VAT_JOIN_STEPS:
		settled -= 1
	var goal := world.goal()
	var shown := settled if goal <= VAT_SHOWN else ceili(float(settled) * VAT_SHOWN / goal)
	shown = mini(shown, mini(settled, VAT_SHOWN))
	var excited := vat.showing and now >= vat.show_start and now < vat.show_start + Vat.SQUISH
	# The lid can come down on them.
	var ceiling := VatView.lid_height(vat, now) - 0.2
	for k in shown:
		var layer := k / VAT_LAYER
		var angle := k * 2.39996 + _beat * (0.16 if layer % 2 == 0 else -0.16)
		var radius := 1.85 * sqrt((k % VAT_LAYER + 0.5) / VAT_LAYER)
		var out := Vector3(sin(angle), 0, cos(angle))
		var hop := absf(sin((_beat * (2.0 if excited else 1.0) + (k % 2) * 0.5) * PI)) * 0.24
		var spin := out.rotated(Vector3.UP, _beat * PI) if k % 4 == 0 else out
		var height := minf(0.8 + layer * 0.45 + hop, ceiling + (k % 7) * 0.01)
		_add(place * (out * radius + Vector3.UP * height), place.basis * spin, 1.15, vat.store[k])
	var top := 0.9 + ceilf(shown / float(VAT_LAYER)) * 0.45
	for k in range(settled, mini(vat.store.size(), settled + 200)):
		var t := clampf((now - vat.joined[k]) / VAT_JOIN_STEPS, 0.0, 1.0)
		var door: Dictionary = Building.ports_of(vat.kind)[vat.doors[k]]
		var angle := vat.joined[k] * 2.39996 + k
		var land := Vector3(sin(angle), 0, cos(angle)) * 1.2 + Vector3.UP * top
		var from: Vector3 = door.pos - door.dir * 0.7
		var at := from.lerp(land, t) + Vector3.UP * sin(t * PI) * 1.1
		at.y = minf(at.y, ceiling)
		_add(place * at, place.basis * -door.dir.rotated(Vector3.UP, t * TAU), 1.0 + t * 0.15, vat.store[k])


## Matches the string machine models: tube on the left, string in the middle,
## catcher on the right, supply line at the back, exit line at the front.
func _draw_machine(machine: Machine, now: float) -> void:
	var place := Transform3D(Basis(Vector3.UP, machine.yaw), machine.pos)
	var right := place.basis.x
	for i in mini(machine.store.size(), 12):
		var angle := i * 2.39996
		var radius := 0.06 + 0.19 * sqrt((i % 6) / 6.0)
		var hop := absf(sin((_beat + (i % 3) * 0.33) * PI)) * 0.04
		var at := Vector3(-0.62 + sin(angle) * radius, 2.24 + (i / 6) * 0.13 + hop, cos(angle) * radius)
		_add(place * at, place.basis.z, 0.6, machine.store[i])
	for item in machine.incoming:
		_add(_along(item, now, machine.id), item.to - item.from, 1.0, item.look)
	for item in machine.playing:
		# Loaded in the tube, then shot at the string over the last step.
		var shot := clampf(now - item.step + 1.0, 0.0, 1.0)
		if shot > 0.0:
			_add(place * Vector3(lerpf(-0.6, -0.12, shot), 1.75, 0), right, 0.9, item.look)
	var queue := 0
	for item in machine.spent:
		if item.from == item.to and now < item.end:
			# Bounces off the string into the catcher, then drops into the exit line.
			var fall: float = (now - item.start) / Machine.FALL
			var at := Vector3(lerpf(-0.12, 0.62, minf(fall * 1.6, 1.0)), 1.75 + sin(minf(fall * 1.6, 1.0) * PI) * 0.5, 0.1)
			if fall > 0.625:
				at = at.lerp(Vector3(0.62, 1.0, 0.65), (fall - 0.625) / 0.375)
			_add(place * at, right, 1.0, item.look)
		elif now < item.end:
			_add(_along(item, now, machine.id), item.to - item.from, 1.0, item.look)
		else:
			# Stuck: line up along the exit line.
			var back: Vector3 = (item.from - item.to).normalized() if item.from != item.to else -right
			_add(item.to + back * 0.2 * queue, -back, 1.0, item.look)
			queue += 1


func _along(item: Dictionary, now: float, id: int) -> Vector3:
	# Different spots across the line, so passing Murmurs don't merge.
	var lane: float = id * 2.4 + item.start * 1.3
	var across: Vector3 = (item.to - item.from).normalized().cross(Vector3.UP) * cos(lane) * 0.09 + Vector3.UP * sin(lane) * 0.06
	var t := clampf((now - item.start) / maxf(item.end - item.start, 1.0), 0.0, 1.0)
	return item.from.lerp(item.to, t) + across + Vector3.UP * absf(sin((_beat + item.start * 0.13) * PI)) * 0.06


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
