class_name MurmurModels
extends RefCounted
## Makes lighter copies of the Murmur model when the game starts, so the real one can
## be as detailed as you like. The far copy is a ball pressed into the model's shape,
## with the texture's colours painted straight onto it.


## The model with about this many triangles or fewer.
static func lighter(model: Mesh, triangles: int) -> Mesh:
	var maker := ImporterMesh.new()
	for surface in model.get_surface_count():
		maker.add_surface(Mesh.PRIMITIVE_TRIANGLES, model.surface_get_arrays(surface))
	maker.generate_lods(25, 60, [])
	var made := ArrayMesh.new()
	for surface in model.get_surface_count():
		var arrays := model.surface_get_arrays(surface)
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		for lod in maker.get_surface_lod_count(surface):
			if indices.size() <= triangles * 3:
				break
			indices = maker.get_surface_lod_indices(surface, lod)
		made.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _only_used(arrays, indices))
	return made


## A bumpy ball of 320 triangles in the model's shape and colours.
static func simplest(model: Mesh, texture: Texture2D) -> Mesh:
	var image: Image = texture.get_image() if texture else null
	if image and image.is_compressed():
		image.decompress()
	var box := model.get_aabb()
	var middle := box.get_center()
	var far := box.size.length()
	var shape := model.generate_triangle_mesh()
	var faces := PackedInt32Array()
	var directions := _ball(faces)
	var points := PackedVector3Array()
	var colors := PackedColorArray()
	for direction in directions:
		var hit := shape.intersect_ray(middle + direction * far, -direction)
		# A gap in the model. Use its outline instead.
		var at: Vector3 = hit.position if hit else middle + direction * box.size * 0.5
		if (at - middle).dot(direction) <= 0.0:
			at = middle + direction * box.size * 0.5
		points.append(at)
		colors.append(_color_at(model, image, hit.face_index, at) if hit and image else Color.WHITE)
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in points.size():
		tool.set_color(colors[i])
		tool.add_vertex(points[i])
	for i in faces:
		tool.add_index(i)
	tool.generate_normals()
	return tool.commit()


static func _color_at(model: Mesh, image: Image, face: int, at: Vector3) -> Color:
	for surface in model.get_surface_count():
		var arrays := model.surface_get_arrays(surface)
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		if face * 3 >= indices.size():
			face -= indices.size() / 3
			continue
		var uvs: Variant = arrays[Mesh.ARRAY_TEX_UV]
		if uvs == null or uvs.is_empty():
			break
		var spots: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var a := indices[face * 3]
		var b := indices[face * 3 + 1]
		var c := indices[face * 3 + 2]
		var mix := Geometry3D.get_triangle_barycentric_coords(at, spots[a], spots[b], spots[c])
		if not mix.is_finite():
			mix = Vector3(1, 0, 0)
		var uv: Vector2 = (uvs[a] * mix.x + uvs[b] * mix.y + uvs[c] * mix.z).posmod(1.0)
		var size := image.get_size()
		return image.get_pixelv(Vector2i(uv * Vector2(size)).clamp(Vector2i.ZERO, size - Vector2i.ONE)).srgb_to_linear()
	return Color.WHITE


## Drops the points that the remaining triangles don't use.
static func _only_used(arrays: Array, indices: PackedInt32Array) -> Array:
	var new_places := {}
	var order := PackedInt32Array()
	var moved := PackedInt32Array()
	for i in indices:
		if not new_places.has(i):
			new_places[i] = order.size()
			order.append(i)
		moved.append(new_places[i])
	var made := []
	made.resize(Mesh.ARRAY_MAX)
	for kind: int in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TEX_UV]:
		if arrays[kind] == null:
			continue
		var kept: Variant = arrays[kind].duplicate()
		kept.resize(order.size())
		for k in order.size():
			kept[k] = arrays[kind][order[k]]
		made[kind] = kept
	made[Mesh.ARRAY_INDEX] = moved
	return made


## Directions spread evenly all around, and the triangles between them.
static func _ball(faces: PackedInt32Array) -> PackedVector3Array:
	var g := (1.0 + sqrt(5.0)) / 2.0
	var points := PackedVector3Array()
	for p: Vector3 in [Vector3(-1, g, 0), Vector3(1, g, 0), Vector3(-1, -g, 0), Vector3(1, -g, 0),
			Vector3(0, -1, g), Vector3(0, 1, g), Vector3(0, -1, -g), Vector3(0, 1, -g),
			Vector3(g, 0, -1), Vector3(g, 0, 1), Vector3(-g, 0, -1), Vector3(-g, 0, 1)]:
		points.append(p.normalized())
	var old := PackedInt32Array([0, 11, 5, 0, 5, 1, 0, 1, 7, 0, 7, 10, 0, 10, 11, 1, 5, 9, 5, 11, 4, 11, 10, 2, 10, 7, 6, 7, 1, 8,
		3, 9, 4, 3, 4, 2, 3, 2, 6, 3, 6, 8, 3, 8, 9, 4, 9, 5, 2, 4, 11, 6, 2, 10, 8, 6, 7, 9, 8, 1])
	for time in 2:
		var halves := {}
		var half := func(a: int, b: int) -> int:
			var key := Vector2i(mini(a, b), maxi(a, b))
			if not halves.has(key):
				halves[key] = points.size()
				points.append((points[a] + points[b]).normalized())
			return halves[key]
		var split := PackedInt32Array()
		for i in range(0, old.size(), 3):
			var ab: int = half.call(old[i], old[i + 1])
			var bc: int = half.call(old[i + 1], old[i + 2])
			var ca: int = half.call(old[i + 2], old[i])
			split.append_array([old[i], ab, ca, old[i + 1], bc, ab, old[i + 2], ca, bc, ab, bc, ca])
		old = split
	# Godot's triangles are clockwise seen from outside.
	for i in range(0, old.size(), 3):
		faces.append_array([old[i], old[i + 2], old[i + 1]])
	return points
