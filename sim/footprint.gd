class_name Footprint
extends RefCounted
## Space between two rotated rectangles on the ground.


## Negative means they overlap. Exact when edges face each other, and never more
## than the true distance otherwise.
static func gap(pos_a: Vector3, yaw_a: float, size_a: Vector2, pos_b: Vector3, yaw_b: float, size_b: Vector2) -> float:
	var between := Vector2(pos_b.x - pos_a.x, pos_b.z - pos_a.z)
	# Ground axes of a building turned by yaw around the up axis.
	var a := [Vector2(cos(yaw_a), -sin(yaw_a)), Vector2(sin(yaw_a), cos(yaw_a))]
	var b := [Vector2(cos(yaw_b), -sin(yaw_b)), Vector2(sin(yaw_b), cos(yaw_b))]
	var widest := -INF
	for axis: Vector2 in a + b:
		var reach_a := absf(axis.dot(a[0])) * size_a.x + absf(axis.dot(a[1])) * size_a.y
		var reach_b := absf(axis.dot(b[0])) * size_b.x + absf(axis.dot(b[1])) * size_b.y
		widest = maxf(widest, absf(between.dot(axis)) - (reach_a + reach_b) / 2.0)
	return widest
