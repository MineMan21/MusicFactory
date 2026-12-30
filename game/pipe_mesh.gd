class_name PipeMesh
extends RefCounted
## Builds a tube along a pipe's path.

const RADIUS := 0.28
const SIDES := 14


static func build(path: PipePath) -> ArrayMesh:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	var rings := path.points.size()
	var side := Vector3.ZERO
	for i in rings:
		var forward := path.points[maxi(i - 1, 0)].direction_to(path.points[mini(i + 1, rings - 1)])
		if side == Vector3.ZERO:
			side = forward.cross(Vector3.UP if absf(forward.y) < 0.9 else Vector3.RIGHT)
		# Carry the last ring's direction along so the tube never twists.
		side = (side - forward * side.dot(forward)).normalized()
		var up := side.cross(forward)
		for k in SIDES + 1:
			var angle := TAU * k / SIDES
			var out := side * cos(angle) + up * sin(angle)
			verts.append(path.points[i] + out * RADIUS)
			normals.append(out)
			uvs.append(Vector2(float(k) / SIDES, path.distances[i]))
			if i > 0 and k > 0:
				var here := i * (SIDES + 1) + k
				var before := here - SIDES - 1
				indices.append_array([before - 1, before, here, before - 1, here, here - 1])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
