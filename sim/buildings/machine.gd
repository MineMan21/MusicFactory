class_name Machine
extends Building
## An instrument that plays one note on its own line of steps.
##
## Notes are decided LEAD steps early. That gives the sound time to reach the
## mixer and the animation time to wind up, so both land on the beat.
## [member store] is the hopper.

const LEAD := 4
## Steps a Murmur takes to fall into the exit line after its note.
const FALL := 3
## Metres per step along a row's shared lines.
const LINE_SPEED := 0.5

## Semitones above the variant's lowest note.
var note: int = 0
var patterns: Array[Pattern] = []
## What's actually playing. Edits are copied here at the start of a bar.
var live_note: int = 0
var live_patterns: Array[Pattern] = []

## Name of the set it belongs to, for editing several together later.
var group := ""
## Player who has its sequencer open, or 0.
var editor: int = 0
var imports: RateMeter
var exports: RateMeter

## On their way along the supply line: {look, start, end, from, to}
var incoming: Array[Dictionary] = []
## About to play: {look, next_look, step}
var playing: Array[Dictionary] = []
## Used and leaving: {look, start, end, from, to, exit}. exit is a pipe id or 0.
var spent: Array[Dictionary] = []
## Machines linked in a row with this one, itself included. Set by the world.
var row: Array[int] = []
var last_played: int = -1000
## The last note that has actually sounded, and the color it made.
var last_hit: int = -1000
var last_look: int = 0
## Notes per bar: {"average", "peak"}.
var demand := {}
var last_skipped: int = -1000


func setup(clock: WorldClock) -> void:
	for i in int(Tuning.value("sequence", "patterns")):
		patterns.append(Pattern.new(Tuning.value("sequence", "bars") * clock.steps_per_bar(), Tuning.value("sequence", "default_change_bars")))
	imports = RateMeter.new(clock.steps_per_bar())
	exports = RateMeter.new(clock.steps_per_bar())
	patterns_changed(clock)
	_go_live()


func patterns_changed(clock: WorldClock) -> void:
	demand = Pattern.demand(patterns, clock.steps_per_bar())


## MIDI number, where 69 is A4.
func midi_note(which: int) -> int:
	return Tuning.building(kind, "lowest_note") + which


func contents() -> Array[int]:
	var all := store.duplicate()
	for list: Array[Dictionary] in [incoming, playing, spent]:
		for item in list:
			all.append(item.look)
	return all


func can_accept(world: World, look: int) -> bool:
	return world.is_grey(look) and store.size() + incoming.size() < buffer


## Arrivals go to whichever machine in the row has the fewest waiting.
func pull(world: World) -> void:
	for port in pipes.size():
		var pipe: Pipe = world.pipes.get(pipes[port])
		if not pipe or pipe.to[0] != id:
			continue
		while pipe.has_arrival():
			var hungriest: Machine = null
			for other_id in row:
				var other: Machine = world.buildings[other_id]
				if other.can_accept(world, pipe.front_look()) and (not hungriest or other._supply() < hungriest._supply()):
					hungriest = other
			if not hungriest:
				break
			hungriest._send(hungriest.incoming, pipe.take(), port_position(port), hungriest.supply_point(), world.step)


func tick(world: World) -> void:
	var step := world.step
	imports.next_step()
	exports.next_step()
	while not incoming.is_empty() and incoming[0].end <= step:
		store.append(incoming.pop_front().look)
		imports.add()
	while not playing.is_empty() and playing[0].step <= step:
		var used: Dictionary = playing.pop_front()
		last_hit = used.step
		last_look = used.next_look
		spent.append({"look": used.next_look, "start": step, "end": step + FALL, "from": exit_point(), "to": exit_point(), "exit": 0})
	_decide(world, step + LEAD)
	_send_out(world)


func supply_point() -> Vector3:
	return pos + Vector3(0, 1, -0.65).rotated(Vector3.UP, yaw)


func exit_point() -> Vector3:
	return pos + Vector3(0.62, 1, 0.65).rotated(Vector3.UP, yaw)


## Used Murmurs that have nowhere to go.
func waiting_to_leave(step: int) -> int:
	var count := 0
	for item in spent:
		count += int(item.end <= step)
	return count


func is_blocked(step: int) -> bool:
	return waiting_to_leave(step) >= Tuning.building(kind, "exit_buffer")


func status(world: World) -> String:
	if is_blocked(world.step):
		return "Exit is blocked" if _exits(world) else "Needs an exit pipe"
	if store.is_empty() and incoming.is_empty() and demand.peak > 0:
		return "Out of %s" % Tuning.creatures()
	return ""


func _decide(world: World, due: int) -> void:
	if due % world.clock.steps_per_bar() == 0:
		_go_live()
	var at := Pattern.locate(live_patterns, due, world.clock.steps_per_bar())
	var length: int = live_patterns[at.pattern].steps[at.step]
	if length == 0:
		return
	if store.is_empty() or is_blocked(world.step):
		last_skipped = due
		return
	playing.append({"look": store.pop_front(), "next_look": world.random_color(), "step": due})
	last_played = due
	world.note_decided.emit(self, due, midi_note(live_note), length)


func _go_live() -> void:
	live_note = note
	live_patterns.assign(patterns.map(func(p: Pattern) -> Pattern: return p.copy()))


func _send_out(world: World) -> void:
	var exits := _exits(world)
	var left: Array[Dictionary] = []
	for item in spent:
		if item.end > world.step:
			left.append(item)
			continue
		var pipe: Pipe = world.pipes.get(item.exit)
		if pipe:
			if pipe.insert(item.look):
				exports.add()
			else:
				left.append(item)
			continue
		# No way out yet, or it was removed: head for one if the row has any.
		item.exit = 0
		if exits:
			var choice: Pipe = exits[_next_out % exits.size()]
			_next_out += 1
			var target: Building = world.buildings[choice.from[0]]
			item.exit = choice.id
			item.from = item.to
			item.to = target.port_position(choice.from[1])
			item.start = world.step
			item.end = world.step + ceili(item.from.distance_to(item.to) / LINE_SPEED)
		left.append(item)
	spent = left


func _exits(world: World) -> Array[Pipe]:
	var found: Array[Pipe] = []
	for other_id in row:
		for pipe_id in world.buildings[other_id].pipes:
			var pipe: Pipe = world.pipes.get(pipe_id)
			if pipe and pipe.from[0] == other_id:
				found.append(pipe)
	return found


func _supply() -> int:
	return store.size() + incoming.size()


func _send(list: Array[Dictionary], look: int, from: Vector3, to: Vector3, step: int) -> void:
	list.append({"look": look, "start": step, "end": step + ceili(from.distance_to(to) / LINE_SPEED), "from": from, "to": to})
	list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.end < b.end)
