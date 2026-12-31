class_name VatView
extends Node3D
## The vat's moving parts: lid, glass, sauce, bottle and counter. Everything is
## worked out from the vat's own timeline, so every player sees the same show.

const RADIUS := 2.2
const FLOOR := 0.6
const REST := 4.2
const PRESSED := 0.95
const SAUCE := Color(0.42, 0.2, 0.1)

var world: World
var vat: Vat
var _lid := ModelLibrary.instance("vat_lid")
var _bottle := ModelLibrary.instance("sauce_bottle")
var _sauce := MeshInstance3D.new()
var _shipped: Label3D


func _init(p_world: World, p_vat: Vat, glass: Material, shipped: Label3D) -> void:
	world = p_world
	vat = p_vat
	var wall := MeshInstance3D.new()
	wall.mesh = CylinderMesh.new()
	wall.mesh.top_radius = RADIUS
	wall.mesh.bottom_radius = RADIUS
	wall.mesh.height = 3.5
	wall.mesh.radial_segments = 40
	wall.mesh.cap_top = false
	wall.mesh.cap_bottom = false
	wall.position.y = FLOOR + 1.75
	wall.material_override = glass
	wall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(wall)
	_sauce.mesh = CylinderMesh.new()
	_sauce.mesh.top_radius = RADIUS - 0.08
	_sauce.mesh.bottom_radius = RADIUS - 0.08
	_sauce.mesh.height = 1.0
	var material := StandardMaterial3D.new()
	material.albedo_color = SAUCE
	material.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	material.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT_WRAP
	_sauce.material_override = material
	add_child(_sauce)
	add_child(_lid)
	add_child(_bottle)
	for side: float in [0.0, PI]:
		var name_tag := Label3D.new()
		name_tag.text = "TERI-\nYAKI"
		name_tag.font_size = 72
		name_tag.pixel_size = 0.0028
		name_tag.outline_size = 0
		name_tag.modulate = Color(0.55, 0.2, 0.16)
		name_tag.position = Vector3(0, 0.55, 0.47).rotated(Vector3.UP, side)
		name_tag.rotation.y = side
		_bottle.add_child(name_tag)
	_shipped = shipped
	add_child(_shipped)


func refresh(now: float) -> void:
	var at := now - vat.show_start
	var beat := now / world.clock.steps_per_beat
	var shaking := vat.showing and at >= 0.0 and at < Vat.SQUISH - 1
	_lid.position = Vector3(sin(now * 9.0) * 0.03 if shaking else 0.0, lid_height(vat, now), 0)
	_lid.rotation.y = beat * 0.15
	# Thuds flat, then springs back.
	var thud := exp(-(at - Vat.SQUISH) * 0.8) if vat.showing and at >= Vat.SQUISH else 0.0
	_lid.scale = Vector3(1.0 + thud * 0.04, 1.0 - thud * 0.3, 1.0 + thud * 0.04)

	# The sauce drains up into the bottle.
	var depth := 0.0
	if vat.showing and at >= Vat.SQUISH:
		depth = 0.32 * (1.0 - smoothstep(Vat.RAISED - 2.0, Vat.COUNTDOWN[0], at))
	_sauce.visible = depth > 0.01
	_sauce.scale.y = maxf(depth, 0.01)
	_sauce.position.y = FLOOR + depth / 2.0

	_bottle.visible = vat.showing and at >= Vat.BOTTLE
	_bottle.position = bottle_position(vat, now)
	var grown := clampf((at - Vat.BOTTLE) / 2.0, 0.0, 1.0)
	var bounce := sin(clampf((at - Vat.BOTTLE) / 5.0, 0.0, 1.0) * PI) * 0.35
	_bottle.scale = Vector3(grown * (1.0 - bounce * 0.4) + 0.001, grown * (1.0 + bounce) + 0.001, grown * (1.0 - bounce * 0.4) + 0.001)
	_bottle.rotation = Vector3(0, 0, sin(now * 8.0) * 0.05 if at > Vat.COUNTDOWN[0] and at < Vat.LAUNCH else 0.0)
	_bottle.rotation.y = maxf(at - Vat.LAUNCH, 0.0) * 0.5

	_shipped.visible = not _bottle.visible
	var text := "" if world.bottles == 0 else "Bottles shipped: %d" % world.bottles
	if _shipped.text != text:
		_shipped.text = text


## Underside of the lid, above the ground.
static func lid_height(vat: Vat, now: float) -> float:
	var at := now - vat.show_start
	var bob := absf(sin(now / 4.0 * PI)) * 0.12
	if not vat.showing or at < 0.0:
		return REST + (bob if not vat.store.is_empty() else 0.0)
	if at < Vat.SQUISH - 1:
		return REST + smoothstep(0.0, 14.0, at) * 0.9
	if at < Vat.SQUISH:
		return lerpf(REST + 0.9, PRESSED, pow(at - Vat.SQUISH + 1.0, 2.0))
	return lerpf(PRESSED, REST, smoothstep(20.0, Vat.RAISED, at))


## Stands on the lid, then flies.
static func bottle_position(vat: Vat, now: float) -> Vector3:
	var flight := maxf(now - vat.show_start - Vat.LAUNCH, 0.0)
	return Vector3(sin(flight * 0.6) * 0.15 * minf(flight, 3.0), lid_height(vat, minf(now, vat.show_start + Vat.LAUNCH)) + 1.0 + flight * flight * 0.55, 0)


## What floats above the vat.
func above_text(now: float) -> String:
	var at := now - vat.show_start
	if vat.showing and at >= Vat.SQUISH:
		if at >= Vat.COUNTDOWN[0] and at < Vat.LAUNCH:
			return str(3 - floori((at - Vat.COUNTDOWN[0]) / 4.0))
		return ""
	var status := vat.status(world)
	return status if status else goal_text(world, vat)


static func goal_text(p_world: World, p_vat: Vat) -> String:
	return "Fill the vat: %d / %d %s" % [p_vat.store.size() if p_vat else 0, p_world.goal(), Tuning.creatures()]
