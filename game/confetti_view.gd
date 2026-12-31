class_name ConfettiView
extends MultiMeshInstance3D
## Bursts of color where notes are played, and the vat's splashes and smoke. It's all
## worked out from the world and the time, so there's nothing to keep track of.

const MOST := 2048
const BITS := 10
const STEPS := 3.0

var world: World
var colors: Array[Color] = []
var _used := 0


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
	_used = 0
	for building: Building in world.buildings.values():
		if building is Machine:
			_draw_pluck(building, now)
		elif building is Vat:
			_draw_vat(building, now)
	multimesh.visible_instance_count = _used


func _draw_pluck(machine: Machine, now: float) -> void:
	var age := (now - machine.last_hit) / STEPS
	if age < 0.0 or age >= 1.0:
		return
	var place := Transform3D(Basis(Vector3.UP, machine.yaw), machine.pos)
	for i in BITS:
		var seed_value := hash([machine.id, machine.last_hit, i])
		var angle := TAU * i / BITS + (seed_value % 100) * 0.01
		var speed := 0.35 + (seed_value / 100 % 100) * 0.006
		var at := Vector3(cos(angle) * speed * age, 1.75 + sin(angle) * speed * age - age * age * 0.5, 0.15 * sin(angle * 3.0))
		_add(place * at, 1.0 - age, age * 9.0 + i, colors[machine.last_look] if i % 3 else Color.WHITE)


func _draw_vat(vat: Vat, now: float) -> void:
	# Party poppers around the rim, on every beat.
	var partying := not vat.is_goal_hidden(world) and vat.store.size() > 5
	if partying:
		var beat := floori(now / world.clock.steps_per_beat)
		var age := now / world.clock.steps_per_beat - beat
		for i in 16:
			var angle := TAU * (i / 4 + beat % 2 * 0.5) / 4.0 + (i % 4 - 1.5) * 0.1
			var out := Vector3(sin(angle), 0, cos(angle))
			var at := out * (2.4 + age * (0.5 + i % 3 * 0.25)) + Vector3.UP * (4.2 + age * (1.6 + i % 4 * 0.3) - age * age * 2.2)
			_add(vat.pos + at, 1.3 * (1.0 - age), age * 7.0 + i, _bright(i + beat))
	if not vat.showing:
		return
	var at_step := now - vat.show_start
	# The big splash: half confetti, half sauce.
	var splash := (at_step - Vat.SQUISH) / 11.0
	if splash >= 0.0 and splash < 1.0:
		for i in 260:
			var angle := i * 2.39996
			var out := Vector3(sin(angle), 0, cos(angle))
			var speed := 2.0 + (i * 37 % 100) * 0.035
			var up := 5.0 + (i * 53 % 100) * 0.05
			var at := out * (1.9 + speed * splash) + Vector3.UP * (1.6 + up * splash - 8.5 * splash * splash)
			if at.y > 0.0:
				_add(vat.pos + at, 2.4 * (1.0 - splash * 0.7), splash * 12.0 + i, VatView.SAUCE if i % 2 else _bright(i / 2))
	# Smoke puffs left behind by the bottle.
	for i in 90:
		var born := Vat.LAUNCH - 3.0 + i * 0.16
		var age := (at_step - born) / 7.0
		if age < 0.0 or age >= 1.0:
			continue
		var angle := i * 2.39996
		var out := Vector3(sin(angle), 0, cos(angle))
		var from := VatView.bottle_position(vat, vat.show_start + born)
		var at := from + out * (0.1 + age * (0.8 + i % 3 * 0.4)) + Vector3.DOWN * age * 0.5
		_add(vat.pos + at, 4.5 * sin(sqrt(age) * PI), angle, Color(1.0, 0.75, 0.35) if age < 0.12 else Color(1, 0.97, 0.94))


func _bright(i: int) -> Color:
	var greys: int = Tuning.value("world", "grey_looks")
	return colors[greys + posmod(i * 5, colors.size() - greys)]


func _add(at: Vector3, size: float, spin: float, color: Color) -> void:
	if _used >= MOST:
		return
	multimesh.set_instance_transform(_used, Transform3D(Basis(Vector3(1, 1, 0).normalized(), spin).scaled(Vector3.ONE * maxf(size, 0.001)), at))
	multimesh.set_instance_color(_used, color)
	_used += 1
