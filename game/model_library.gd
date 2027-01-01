class_name ModelLibrary
extends RefCounted
## Finds the mesh and crayon texture for a model by its id. Replacing
## assets/textures/<id>/albedo.png is all it takes to change a model's look.

const FOLDER := "res://assets/models/"

static var _meshes := {}
static var _materials := {}


static func mesh(id: String) -> Mesh:
	if not _meshes.has(id):
		var scene: Node = load(find_model(id)).instantiate()
		_meshes[id] = _join_parts(scene)
		scene.free()
	return _meshes[id]


## The file for a model. Capital letters don't matter, so Scanner.glb works too.
## If there are two, the newest wins.
static func find_model(id: String, folder := FOLDER) -> String:
	var found: Array[String] = []
	for file in ResourceLoader.list_directory(folder):
		if file.to_lower() == id + ".glb":
			found.append(folder + file)
	# Godot keeps its converted copy of a file after it's deleted. Skip those,
	# except in an exported game, where there are only converted copies.
	var real := found.filter(func(path: String) -> bool: return FileAccess.file_exists(path))
	if real:
		found.assign(real)
	if found.is_empty():
		return folder + id + ".glb"
	found.sort_custom(func(a: String, b: String) -> bool:
		return FileAccess.get_modified_time(a) > FileAccess.get_modified_time(b))
	if found.size() > 1:
		push_warning("There are %d models called %s. Using the newest, %s" % [found.size(), id, found[0]])
	return found[0]


## A model can be made of any number of objects, moved and scaled however.
static func _join_parts(scene: Node) -> Mesh:
	var parts := scene.find_children("*", "MeshInstance3D", true, false)
	if scene is MeshInstance3D:
		parts.push_front(scene)
	var tool := SurfaceTool.new()
	for part: MeshInstance3D in parts:
		var place := Transform3D.IDENTITY
		var node: Node = part
		while node is Node3D:
			place = node.transform * place
			node = node.get_parent()
		if parts.size() == 1 and part.mesh.get_surface_count() == 1 and place.is_equal_approx(Transform3D.IDENTITY):
			return part.mesh
		for surface in part.mesh.get_surface_count():
			tool.append_from(part.mesh, surface, place)
	# Lighter versions, which Godot picks by itself when the model is far away.
	var maker := ImporterMesh.new()
	maker.add_surface(Mesh.PRIMITIVE_TRIANGLES, tool.commit_to_arrays())
	maker.generate_lods(25, 60, [])
	return maker.get_mesh()


static func material(id: String) -> StandardMaterial3D:
	if not _materials.has(id):
		var made := StandardMaterial3D.new()
		made.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
		made.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT_WRAP
		made.roughness = 1.0
		# Show both sides, as Blender does, so inside-out faces aren't see-through.
		made.cull_mode = BaseMaterial3D.CULL_DISABLED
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
