class_name WorldView
extends Node3D
## Shows the buildings and pipes, and keeps their displays up to date.

const LAYER_SOLID := 1
const LAYER_PIPE := 2

var world: World
var murmurs := MurmurView.new()
var _nodes := {}
var _pipe_material := ShaderMaterial.new()


func start(p_world: World) -> void:
	world = p_world
	murmurs.world = world
	add_child(murmurs)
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
		elif building.kind == "bin":
			_set_text(node.get_node("Above"), "%d / %d" % [building.store.size(), building.buffer])


## A short description of something in the world, for the crosshair.
func describe(id: int) -> String:
	if world.pipes.has(id):
		var pipe := world.pipes[id]
		var info: Dictionary = Tuning.value("pipe", "tiers")[pipe.tier]
		return "%s: %d of %d per bar%s" % [info.name, pipe.meter.per_bar(), info.capacity_per_bar, ", backed up" if pipe.is_backed_up() else ""]
	if world.buildings.has(id):
		return Tuning.building(world.buildings[id].kind, "name")
	return ""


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
	add_child(node)
	_nodes[building.id] = node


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
