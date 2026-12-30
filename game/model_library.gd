class_name ModelLibrary
extends RefCounted
## Finds the mesh and crayon texture for a model by its id. Replacing
## assets/textures/<id>/albedo.png is all it takes to change a model's look.

static var _meshes := {}
static var _materials := {}


static func mesh(id: String) -> Mesh:
	if not _meshes.has(id):
		var scene: Node = load("res://assets/models/%s.glb" % id).instantiate()
		_meshes[id] = scene.find_children("*", "MeshInstance3D", true, false)[0].mesh
		scene.free()
	return _meshes[id]


static func material(id: String) -> StandardMaterial3D:
	if not _materials.has(id):
		var made := StandardMaterial3D.new()
		made.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
		made.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT_WRAP
		made.roughness = 1.0
		var path := "res://assets/textures/%s/albedo.png" % id
		if ResourceLoader.exists(path):
			made.albedo_texture = load(path)
		else:
			push_warning("%s is missing, so %s will be plain" % [path, id])
		_materials[id] = made
	return _materials[id]


static func instance(id: String) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh(id)
	node.material_override = material(id)
	return node


static func ghost(color: Color) -> StandardMaterial3D:
	var made := StandardMaterial3D.new()
	made.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	made.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	made.albedo_color = color
	return made
