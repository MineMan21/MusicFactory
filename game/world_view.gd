class_name WorldView
extends Node3D
## Shows the buildings and pipes, and keeps their displays up to date.

const LAYER_SOLID := 1
const LAYER_PIPE := 2

var world: World
var murmurs := MurmurView.new()
var confetti := ConfettiView.new()
var _nodes := {}
var _pipe_material := ShaderMaterial.new()
var _string_shader := ShaderMaterial.new()


func start(p_world: World) -> void:
	world = p_world
	murmurs.world = world
	add_child(murmurs)
	confetti.world = world
	confetti.colors = murmurs.colors
	add_child(confetti)
	_string_shader.shader = preload("res://game/string.gdshader")
	_pipe_material.shader = preload("res://game/clear_pipe.gdshader")
	world.building_added.connect(_add_building)
	world.pipe_added.connect(_add_pipe)
	world.building_removed.connect(func(b: Building) -> void: _remove(b.id))
	world.pipe_removed.connect(func(p: Pipe) -> void: _remove(p.id))
	for building: Building in world.buildings.values():
		_add_building(building)
	for pipe: Pipe in world.pipes.values():
		_add_pipe(pipe)


func refresh(position_in_steps: float, fraction: float) -> void:
	murmurs.refresh(position_in_steps, fraction)
	confetti.refresh(position_in_steps)
	var beat := position_in_steps / world.clock.steps_per_beat
	var bob := pow(absf(cos(beat * PI)), 6.0) * 0.035
	for building: Building in world.buildings.values():
		var node: Node3D = _nodes[building.id]
		node.get_node("Model").scale = Vector3(1.0 + bob * 0.5, 1.0 - bob, 1.0 + bob * 0.5)
		if building is Vacuum:
			var text := "IN %d\nOUT %d\nper bar" % [building.imports.per_bar(), building.exports.per_bar()]
			_set_text(node.get_node("Sign"), text)
			_set_text(node.get_node("OtherSign"), text)
			_set_text(node.get_node("Above"), building.status(world))
		elif building is Nest:
			_set_text(node.get_node("Above"), _nest_text(building))
		elif building is Machine:
			_set_text(node.get_node("Sign"), _machine_text(building))
			node.get_node("Sign").font_size = 64 if node.get_node("Sign").text.length() < 20 else 48
			_set_text(node.get_node("Above"), building.status(world))
			var since := maxf(position_in_steps - building.last_hit, 0.0)
			node.get_node("String").set_instance_shader_parameter("shake", 0.12 * exp(-since / 2.5))
		elif building is Vat:
			var parts: VatView = node.get_node("Parts")
			parts.refresh(position_in_steps)
			_set_text(node.get_node("Above"), parts.above_text(position_in_steps))
			# Clear of the bottle.
			node.get_node("Above").position.y = 8.3 if building.showing else 7.0
			node.get_node("Above").font_size = 420 if building.is_goal_hidden(world) else 160
		elif building.kind == "bin":
			_set_text(node.get_node("Above"), "%d / %d" % [building.store.size(), building.buffer])


## A short description of something in the world, for the crosshair.
func describe(id: int) -> String:
	if world.pipes.has(id):
		var pipe := world.pipes[id]
		var info: Dictionary = Tuning.value("pipe", "tiers")[pipe.tier]
		return "%s: %d of %d per bar%s" % [info.name, pipe.meter.per_bar(), info.capacity_per_bar, ", backed up" if pipe.is_backed_up() else ""]
	if world.buildings.has(id):
		var building := world.buildings[id]
		var text: String = Tuning.building(building.kind, "name")
		if building is Machine:
			text += ": %s\n%d of %d waiting to play" % [NoteNames.of(building.midi_note(building.note)), building.store.size(), building.buffer]
		return text
	return ""


## What the scanner says about anything that isn't an instrument.
func scan(id: int) -> String:
	if world.pipes.has(id):
		var pipe := world.pipes[id]
		var info: Dictionary = Tuning.value("pipe", "tiers")[pipe.tier]
		return "%s\nCarrying %d per bar, up to %d\n%d %s inside%s" % [info.name, pipe.meter.per_bar(), info.capacity_per_bar,
			pipe.looks.size(), Tuning.creatures(pipe.looks.size()), ". Backed up!" if pipe.is_backed_up() else ""]
	var building: Building = world.buildings.get(id)
	if not building:
		return ""
	var title: String = Tuning.building(building.kind, "name")
	if building is Nest:
		return "%s\n%s" % [title, _nest_text(building)]
	if building is Vacuum:
		var status: String = building.status(world)
		return "%s\nImporting %d per bar      Exporting %d per bar%s" % [title, building.imports.per_bar(), building.exports.per_bar(), "\n" + status if status else ""]
	if building is Vat:
		return "%s\n%s\nIn %d per bar%s" % [title, "Working on it..." if building.is_goal_hidden(world) else VatView.goal_text(world, building), building.imports.per_bar(),
			"      Bottles shipped: %d" % world.bottles if world.revealed else ""]
	var coming := 0
	var going := 0
	for pipe_id in building.pipes:
		if pipe_id:
			var pipe := world.pipes[pipe_id]
			if pipe.to[0] == id:
				coming += pipe.meter.per_bar()
			else:
				going += pipe.meter.per_bar()
	return "%s\nIn %d per bar      Out %d per bar\n%d of %d inside" % [title, coming, going, building.store.size(), building.buffer]


## Such as "6 per bar, peak 12".
static func rate_text(machine: Machine) -> String:
	if machine.demand.peak == 0:
		return "nothing yet"
	var text := "%s per bar" % String.num(machine.demand.average, 1).trim_suffix(".0")
	return text if machine.demand.peak <= machine.demand.average else "%s, peak %d" % [text, machine.demand.peak]


func _machine_text(machine: Machine) -> String:
	return "%s   %s" % [NoteNames.of(machine.midi_note(machine.note)), "silent" if machine.demand.peak == 0 else rate_text(machine)]


func _nest_text(nest: Nest) -> String:
	if nest.count > 0:
		return "%d %s" % [nest.count, Tuning.creatures(nest.count)]
	if nest.hand_only > 0:
		return "%d shy %s\nGrab them by hand" % [nest.hand_only, Tuning.creatures(nest.hand_only)]
	return "Empty"


func _set_text(label: Label3D, text: String) -> void:
	if label.text != text:
		label.text = text


func _add_building(building: Building) -> void:
	var size: Vector2 = Tuning.building(building.kind, "size")
	var height: float = Tuning.building(building.kind, "height")
	var node := StaticBody3D.new()
	node.collision_layer = LAYER_SOLID
	node.set_meta("id", building.id)
	node.position = building.pos
	node.rotation.y = building.yaw
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(size.x, height, size.y)
	shape.position.y = height / 2.0
	node.add_child(shape)
	var model := ModelLibrary.instance(building.kind)
	model.name = "Model"
	node.add_child(model)
	node.add_child(_label("Above", Vector3(0, height + 0.55, 0), 0.0, 56, true))
	if building is Vacuum:
		node.add_child(_label("Sign", Vector3(0.88, 0.9, 0), PI / 2, 28, false))
		node.add_child(_label("OtherSign", Vector3(-0.88, 0.9, 0), -PI / 2, 28, false))
		var nest := world.buildings[building.nest_id]
		var mouth := building.pos + Vector3(0, 0.85, -0.9).rotated(Vector3.UP, building.yaw)
		building.imported.connect(func(look: int) -> void:
			var start := nest.pos + Vector3(randf_range(-0.7, 0.7), 1.0, randf_range(-0.7, 0.7))
			murmurs.fly(start, mouth, look, world.step))
	if building is Vat:
		var parts := VatView.new(world, building, _pipe_material, _label("Shipped", Vector3(0, 6.0, 0), 0.0, 40, true))
		parts.name = "Parts"
		node.add_child(parts)
		node.get_node("Above").position.y = 7.0
		node.get_node("Above").font_size = 160
	if building is Machine:
		_add_machine_parts(node, building.kind)
	add_child(node)
	_nodes[building.id] = node


## The parts of an instrument that aren't in its model: clear lines and the string.
func _add_machine_parts(node: Node3D, kind: String) -> void:
	for z: float in [-0.65, 0.65]:
		var line := MeshInstance3D.new()
		line.mesh = PipeMesh.build(PipePath.new(Vector3(-1, 1, z), Vector3.RIGHT, Vector3(1, 1, z), Vector3.LEFT))
		line.material_override = _pipe_material
		line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(line)
	var top: float = Tuning.building(kind, "string_top")
	var cord := MeshInstance3D.new()
	cord.name = "String"
	cord.mesh = CylinderMesh.new()
	cord.mesh.height = top - 0.4
	cord.mesh.top_radius = Tuning.building(kind, "string_radius")
	cord.mesh.bottom_radius = cord.mesh.top_radius
	cord.mesh.rings = 16
	cord.position.y = (top + 0.4) / 2.0
	var material: ShaderMaterial = _string_shader.duplicate()
	material.set_shader_parameter("length_m", top - 0.4)
	cord.material_override = material
	node.add_child(cord)
	node.add_child(_label("Sign", Vector3(0, 0.5, 1.0), 0.0, 32, false))


func _add_pipe(pipe: Pipe) -> void:
	var node := StaticBody3D.new()
	node.collision_layer = LAYER_PIPE
	node.set_meta("id", pipe.id)
	var tube := MeshInstance3D.new()
	tube.mesh = PipeMesh.build(pipe.path)
	tube.material_override = _pipe_material
	tube.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(tube)
	# Capsules along the pipe, so it can be pointed at.
	for i in range(0, PipePath.SEGMENTS, 4):
		var a := pipe.path.points[i]
		var b := pipe.path.points[i + 4]
		var shape := CollisionShape3D.new()
		shape.shape = CapsuleShape3D.new()
		shape.shape.radius = PipeMesh.RADIUS
		shape.shape.height = a.distance_to(b) + PipeMesh.RADIUS * 2.0
		shape.transform = Transform3D(Basis(Quaternion(Vector3.UP, a.direction_to(b))), (a + b) / 2.0)
		node.add_child(shape)
	add_child(node)
	_nodes[pipe.id] = node


func _remove(id: int) -> void:
	_nodes[id].queue_free()
	_nodes.erase(id)


func _label(label_name: String, at: Vector3, yaw: float, font_size: int, billboard: bool) -> Label3D:
	var label := Label3D.new()
	label.name = label_name
	label.position = at
	label.rotation.y = yaw
	label.font_size = font_size * 2
	label.pixel_size = 0.0025
	label.outline_size = 24 if billboard else 0
	label.outline_modulate = Color(1, 0.98, 0.92)
	label.modulate = Color(0.27, 0.24, 0.33)
	label.line_spacing = -10.0
	if billboard:
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	return label
