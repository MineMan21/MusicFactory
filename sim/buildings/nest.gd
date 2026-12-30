class_name Nest
extends Building
## A finite source of grey Murmurs.

var count: int = 0
## Fallback Murmurs. Vacuums can't take these, only hands can.
var hand_only: int = 0


func can_accept(world: World, look: int) -> bool:
	return world.is_grey(look)


func accept(_world: World, _look: int) -> void:
	count += 1


func tick(_world: World) -> void:
	pass
