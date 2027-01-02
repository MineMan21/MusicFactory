class_name SkyView
extends Node3D
## The sky, sun and light. Pictures come from assets/sky and numbers from
## data/sky.cfg. Every picture is optional.

const FOLDER := "res://assets/sky/"
const PICTURES := {"sides": "sky.png", "overhead": "sky_top.png", "sun": "sun.png", "clouds": "clouds.png"}

var look := ShaderMaterial.new()
var sun := DirectionalLight3D.new()
var surroundings := Environment.new()


func _init() -> void:
	look.shader = preload("res://game/sky.gdshader")
	surroundings.background_mode = Environment.BG_SKY
	surroundings.sky = Sky.new()
	surroundings.sky.sky_material = look
	# Nothing in the game is shiny, so reflections of the sky can be tiny.
	surroundings.sky.radiance_size = Sky.RADIANCE_SIZE_32
	surroundings.sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	surroundings.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	surroundings.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	var holder := WorldEnvironment.new()
	holder.environment = surroundings
	add_child(holder)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 60.0
	add_child(sun)
	reload()


func reload(folder := FOLDER) -> void:
	for slot: String in PICTURES:
		look.set_shader_parameter(slot, _picture(folder + PICTURES[slot]))
	look.set_shader_parameter("painted", look.get_shader_parameter("sides") != null)
	look.set_shader_parameter("top_color", Tuning.sky("sky", "top"))
	look.set_shader_parameter("horizon_color", Tuning.sky("sky", "horizon"))
	look.set_shader_parameter("below_color", Tuning.sky("sky", "below"))
	look.set_shader_parameter("turn", deg_to_rad(Tuning.sky("sky", "turn")))
	var toward := direction(Tuning.sky("sun", "side"), Tuning.sky("sun", "height"))
	look.set_shader_parameter("sun_direction", toward)
	look.set_shader_parameter("sun_size", deg_to_rad(clampf(Tuning.sky("sun", "size"), 0.1, 120.0)))
	look.set_shader_parameter("cloud_speed", deg_to_rad(Tuning.sky("clouds", "speed")) / 60.0)
	sun.basis = Basis.looking_at(-toward, Vector3.UP if absf(toward.y) < 0.999 else Vector3.BACK)
	sun.light_color = Tuning.sky("sun", "color")
	sun.light_energy = Tuning.sky("sun", "brightness")
	sun.shadow_opacity = Tuning.sky("sun", "shadow")
	surroundings.ambient_light_color = Tuning.sky("light", "color")
	surroundings.ambient_light_energy = Tuning.sky("light", "brightness")


## Which way a place in sky.png is. side: degrees right of the middle.
static func direction(side: float, height: float) -> Vector3:
	return Vector3(0, 0, -1).rotated(Vector3.RIGHT, deg_to_rad(height)).rotated(Vector3.UP, -deg_to_rad(side))


## Reads the file itself when it can, so P shows a new picture straight away.
func _picture(path: String) -> Texture2D:
	if FileAccess.file_exists(path):
		var image := Image.load_from_file(ProjectSettings.globalize_path(path))
		if image:
			return ImageTexture.create_from_image(image)
		push_warning("%s can't be read as a picture" % path)
		return null
	# An exported game has only Godot's converted copy.
	return load(path) if ResourceLoader.exists(path) else null
