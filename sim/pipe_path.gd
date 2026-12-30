class_name PipePath
extends RefCounted
## The curve a pipe follows, with quick lookup by distance.

const SEGMENTS := 32

var points := PackedVector3Array()
var distances := PackedFloat32Array()
var length: float


func _init(from: Vector3, from_dir: Vector3, to: Vector3, to_dir: Vector3) -> void:
	var reach := maxf(from.distance_to(to) * 0.4, 0.3)
	var a := from + from_dir * reach
	var b := to + to_dir * reach
	for i in SEGMENTS + 1:
		points.append(from.bezier_interpolate(a, b, to, float(i) / SEGMENTS))
		if i > 0:
			length += points[i - 1].distance_to(points[i])
		distances.append(length)


func position_at(distance: float) -> Vector3:
	var i := _segment(distance)
	var span := distances[i + 1] - distances[i]
	return points[i].lerp(points[i + 1], (distance - distances[i]) / span if span > 0.0 else 0.0)


func direction_at(distance: float) -> Vector3:
	var i := _segment(distance)
	return points[i].direction_to(points[i + 1])


func _segment(distance: float) -> int:
	return clampi(distances.bsearch(distance) - 1, 0, SEGMENTS - 1)
