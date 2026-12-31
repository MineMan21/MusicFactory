class_name ConfettiView
extends MultiMeshInstance3D
## A little burst of color wherever a Murmur has just played its note. It's all
## worked out from the world and the time, so there's nothing to keep track of.

const MOST := 2048
const BITS := 10
const STEPS := 3.0

var world: World
var colors: Array[Color] = []


func _init() -> void:
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	var bit := BoxMesh.new()
	bit.size = Vector3(0.1, 0.1, 0.03)
	multimesh.mesh = bit
	multimesh.instance_count = MOST
	multimesh.visible_instance_count = 0
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	material_override = material
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3.ONE * -500, Vector3.ONE * 1000)


func refresh(now: float) -> void:
	var used := 0
	for building: Building in world.buildings.values():
		if not building is Machine:
			continue
		var place := Transform3D(Basis(Vector3.UP, building.yaw), building.pos)
		var age: float = (now - building.last_hit) / STEPS
		if age < 0.0 or age >= 1.0:
			continue
		for i in BITS:
			if used >= MOST:
				break
			var seed_value := hash([building.id, building.last_hit, i])
			var angle := TAU * i / BITS + (seed_value % 100) * 0.01
			var speed := 0.35 + (seed_value / 100 % 100) * 0.006
			var at := Vector3(cos(angle) * speed * age, 1.75 + sin(angle) * speed * age - age * age * 0.5, 0.15 * sin(angle * 3.0))
			var basis := Basis(Vector3(1, 1, 0).normalized(), age * 9.0 + i).scaled(Vector3.ONE * (1.0 - age))
			multimesh.set_instance_transform(used, place * Transform3D(basis, at))
			multimesh.set_instance_color(used, colors[building.last_look] if i % 3 else Color.WHITE)
			used += 1
	multimesh.visible_instance_count = used
