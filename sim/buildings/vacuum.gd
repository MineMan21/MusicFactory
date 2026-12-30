class_name Vacuum
extends Building
## Pulls Murmurs out of the nest beside it and into a pipe.

signal imported(look: int)

var nest_id: int = 0
var imports: RateMeter
var exports: RateMeter
var _credit: float = 0.0


func can_accept(_world: World, _look: int) -> bool:
	return false


func tick(world: World) -> void:
	imports.next_step()
	exports.next_step()
	exports.add(push(world))
	var per_step: float = Tuning.building(kind, "import_per_bar") / float(world.clock.steps_per_bar())
	_credit = minf(_credit + per_step, maxf(per_step, 1.0))
	var nest: Nest = world.buildings[nest_id]
	while _credit >= 1.0 and store.size() < buffer and nest.count > 0:
		_credit -= 1.0
		nest.count -= 1
		var look := world.random_grey()
		store.append(look)
		imports.add()
		imported.emit(look)


func status(world: World) -> String:
	var nest: Nest = world.buildings[nest_id]
	if pipes[0] == 0:
		return "Needs a pipe"
	if nest.count == 0 and store.is_empty():
		return "Nest is empty"
	if store.size() >= buffer and exports.per_bar() == 0:
		return "Pipe is full"
	return ""
