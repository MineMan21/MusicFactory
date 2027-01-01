class_name World
extends RefCounted
## The whole game state, with no graphics or sound. The host owns the real one.
##
## Players never change it directly. They send commands to [method apply], which
## checks them. Time moves only through [method tick], once per 16th-note step.

signal building_added(building: Building)
signal building_removed(building: Building)
signal pipe_added(pipe: Pipe)
signal pipe_removed(pipe: Pipe)
## A machine will play this note. The step is still a little way off.
signal note_decided(machine: Machine, step: int, midi_note: int, length: int)
## The vat will make this sound. Also a little way off.
signal cue_decided(vat: Vat, step: int, cue: String)
## "squish", "launch" or "done", as it happens. count is how many were squished.
signal show_moment(vat: Vat, moment: String, count: int)

var clock: WorldClock
var step: int = 0
var buildings: Dictionary[int, Building] = {}
var pipes: Dictionary[int, Pipe] = {}
## Murmurs each player carries, by player id.
var carried: Dictionary[int, Array] = {}
var inventories: Dictionary[int, Inventory] = {}
## How many vat goals have been met.
var goals_met: int = 0
## Whether the players know what the vat does. Nothing they can read may give it
## away before this is true.
var revealed := false
## Murmurs squished so far, and bottles sent off world.
var squished: int = 0
var bottles: int = 0
var rng := RandomNumberGenerator.new()
var _next_id: int = 1


func _init(p_clock: WorldClock) -> void:
	clock = p_clock


func load_map() -> void:
	for info: Dictionary in Tuning.map("nests"):
		var nest: Nest = _add_building("nest", info.pos, 0.0)
		nest.count = info.count


func add_player(player: int) -> void:
	carried[player] = []
	inventories[player] = Inventory.new()


func tick() -> void:
	step += 1
	for pipe: Pipe in pipes.values():
		pipe.advance()
	for building: Building in buildings.values():
		building.pull(self)
	for pipe: Pipe in pipes.values():
		pipe.settle()
	for building: Building in buildings.values():
		building.tick(self)
	var wait: int = Tuning.value("fallback", "bars_per_respawn") * clock.steps_per_bar()
	if step % wait == 0:
		_respawn_if_stuck()


# The vat

func goal() -> int:
	var goals: Array = Tuning.value("vat", "goals")
	if goals_met < goals.size():
		return goals[goals_met]
	return roundi(goals[-1] * pow(Tuning.value("vat", "goal_growth"), goals_met - goals.size() + 1))


func finish_goal(count: int) -> void:
	goals_met += 1
	squished += count
	revealed = true


## The vat, or null if nobody has built one.
func vat() -> Vat:
	for building: Building in buildings.values():
		if building is Vat:
			return building
	return null


# Looks: greys are numbered first, then colorful ones.

func random_grey() -> int:
	return rng.randi_range(0, Tuning.value("world", "grey_looks") - 1)


func is_grey(look: int) -> bool:
	return look < Tuning.value("world", "grey_looks")


func random_color() -> int:
	return Tuning.value("world", "grey_looks") + rng.randi_range(0, Tuning.value("world", "color_looks") - 1)


# Commands

## Checks and carries out one player action. Returns {"ok": bool, "error": String,
## "id": int}. The error is written for the player to read.
func apply(player: int, command: Dictionary) -> Dictionary:
	if not carried.has(player):
		return _fail("Unknown player")
	var result := _carry_out(player, command)
	var greys: int = carried[player].filter(is_grey).size()
	inventories[player].show_stack("greys", greys > 0)
	inventories[player].show_stack("colorfuls", carried[player].size() > greys)
	return result


func _carry_out(player: int, command: Dictionary) -> Dictionary:
	match command.get("type"):
		"place": return _place(command.kind, command.pos, command.yaw)
		"connect": return _connect(command.from, command.to)
		"remove": return _remove(player, command.id)
		"grab": return _grab(player, command.id)
		"put": return _put(player, command.id)
		"set_note": return _set_note(player, command.id, command.note)
		"set_pattern": return _set_pattern(player, command.id, command.pattern, command.steps, command.bars, command.get("play_when_empty", false))
		"open_editor": return _open_editor(player, command.id)
		"close_editor": return _close_editor(player, command.id)
		"move_item": return _done() if inventories[player].swap(command.from, command.to) else _fail("No such slot")
		"debug_fill_vat":
			if not vat():
				return _fail("Build the vat first")
			while vat().store.size() < goal() - command.short:
				vat().accept(self, random_color())
			return _done()
		"debug_set_nests":
			for building: Building in buildings.values():
				if building is Nest:
					building.count = command.count
			return _done()
	return _fail("Unknown action")


## Why something can't go here, or "" if it can. Used by the ghost preview too.
func placement_error(kind: String, pos: Vector3, yaw: float) -> String:
	if not Tuning.building(kind, "buildable", false):
		return "That can't be built"
	if kind == "vat" and vat():
		return "There's already a vat"
	var half: float = Tuning.map("half_size")
	if absf(pos.x) > half or absf(pos.z) > half:
		return "Outside the map"
	var size: Vector2 = Tuning.building(kind, "size")
	for other: Building in buildings.values():
		if Footprint.gap(pos, yaw, size, other.pos, other.yaw, Tuning.building(other.kind, "size")) < -0.01:
			return "Something is in the way"
	if kind == "vacuum" and _nest_beside(pos, yaw) == 0:
		return "Needs to be next to a nest"
	for side in _row_neighbors(kind, pos, yaw):
		var facing := (pos - side.pos).normalized()
		for port in side.pipes.size():
			if side.pipes[port] and side.port_direction(port).dot(facing) > 0.9:
				return "A pipe is in the way"
	return ""


## True if the port is joined to the next machine in a row, so no pipe fits.
func is_port_covered(building: Building, port: int) -> bool:
	if building is Machine:
		for side in _row_neighbors(building.kind, building.pos, building.yaw):
			if building.port_direction(port).dot((side.pos - building.pos).normalized()) > 0.9:
				return true
	return false


## Works out which way a pipe between two ports would flow. Returns the ends as
## {"from", "to", "path", "error"}. The order of the arguments only matters
## between two junctions.
func plan_pipe(a: Array, b: Array) -> Dictionary:
	var plan := {"from": a, "to": b, "path": null, "error": ""}
	for end: Array in [a, b]:
		if not buildings.has(end[0]) or end[1] < 0 or end[1] >= buildings[end[0]].pipes.size():
			plan.error = "That isn't there any more"
			return plan
	var a_type := _port_type(a)
	var b_type := _port_type(b)
	if a_type == "in" or b_type == "out":
		plan.from = b
		plan.to = a
	var start: Building = buildings[plan.from[0]]
	var end: Building = buildings[plan.to[0]]
	plan.path = PipePath.new(start.port_position(plan.from[1]), start.port_direction(plan.from[1]),
			end.port_position(plan.to[1]), end.port_direction(plan.to[1]))
	if a[0] == b[0]:
		plan.error = "Connect it to something else"
	elif a_type == b_type and a_type != "any":
		plan.error = "Both ends are %s" % ("exits" if a_type == "out" else "entrances")
	elif start.pipes[plan.from[1]] or end.pipes[plan.to[1]]:
		plan.error = "Already has a pipe"
	elif is_port_covered(start, plan.from[1]) or is_port_covered(end, plan.to[1]):
		plan.error = "Already linked to the next machine"
	elif plan.path.length < Tuning.value("pipe", "min_length"):
		plan.error = "Too close"
	elif plan.path.length > Tuning.value("pipe", "max_length"):
		plan.error = "Too far"
	return plan


func _place(kind: String, pos: Vector3, yaw: float) -> Dictionary:
	pos.y = 0.0
	var error := placement_error(kind, pos, yaw)
	if error:
		return _fail(error)
	return _done(_add_building(kind, pos, yaw).id)


func _connect(a: Array, b: Array) -> Dictionary:
	var plan := plan_pipe(a, b)
	if plan.error:
		return _fail(plan.error)
	var pipe := Pipe.new(_new_id(), 0, plan.from, plan.to, plan.path, clock)
	pipes[pipe.id] = pipe
	buildings[pipe.from[0]].pipes[pipe.from[1]] = pipe.id
	buildings[pipe.to[0]].pipes[pipe.to[1]] = pipe.id
	pipe_added.emit(pipe)
	return _done(pipe.id)


## Murmurs inside go to the player, so none are lost.
func _remove(player: int, id: int) -> Dictionary:
	if pipes.has(id):
		_remove_pipe(player, pipes[id])
		return _done()
	if not buildings.has(id):
		return _fail("Already gone")
	var building := buildings[id]
	if not Tuning.building(building.kind, "buildable", false):
		return _fail("That can't be removed")
	if building is Vat and building.showing:
		return _fail("Not right now!")
	for pipe_id in building.pipes.duplicate():
		if pipe_id:
			_remove_pipe(player, pipes[pipe_id])
	carried[player].append_array(building.contents())
	buildings.erase(id)
	_link_rows()
	building_removed.emit(building)
	return _done()


func _remove_pipe(player: int, pipe: Pipe) -> void:
	carried[player].append_array(Array(pipe.looks()))
	buildings[pipe.from[0]].pipes[pipe.from[1]] = 0
	buildings[pipe.to[0]].pipes[pipe.to[1]] = 0
	pipes.erase(pipe.id)
	pipe_removed.emit(pipe)


## Edits are heard from the next bar whose notes aren't decided yet.
func _set_note(player: int, id: int, note: int) -> Dictionary:
	var error := _editing_error(player, id)
	if error:
		return _fail(error)
	var machine: Machine = buildings[id]
	if note < 0 or note >= 12:
		return _fail("No such note")
	machine.note = note
	return _done()


func _set_pattern(player: int, id: int, index: int, steps: PackedInt32Array, bars: int, play_when_empty: bool) -> Dictionary:
	var error := _editing_error(player, id)
	if error:
		return _fail(error)
	var machine: Machine = buildings[id]
	if index < 0 or index >= machine.patterns.size() or steps.size() != machine.patterns[index].steps.size():
		return _fail("No such pattern")
	if bars < 1 or bars > 999 or Array(steps).any(func(length: int) -> bool: return length < 0 or length > steps.size()):
		return _fail("That doesn't fit the pattern")
	machine.patterns[index].steps = steps.duplicate()
	machine.patterns[index].bars = bars
	machine.patterns[index].play_when_empty = play_when_empty
	machine.patterns_changed(clock)
	return _done()


## Only one player edits a machine at a time.
func _open_editor(player: int, id: int) -> Dictionary:
	var error := _editing_error(player, id)
	if error:
		return _fail(error)
	buildings[id].editor = player
	return _done()


func _close_editor(player: int, id: int) -> Dictionary:
	var machine := buildings.get(id) as Machine
	if machine and machine.editor == player:
		machine.editor = 0
	return _done()


func _editing_error(player: int, id: int) -> String:
	var machine := buildings.get(id) as Machine
	if not machine:
		return "That isn't an instrument"
	if machine.editor and machine.editor != player:
		return "Someone else is editing this"
	return ""


func _grab(player: int, id: int) -> Dictionary:
	var nest := buildings.get(id) as Nest
	if not nest:
		return _fail("Nothing to grab")
	if nest.hand_only > 0:
		nest.hand_only -= 1
	elif nest.count > 0:
		nest.count -= 1
	else:
		return _fail("The nest is empty")
	carried[player].append(random_grey())
	return _done()


func _put(player: int, id: int) -> Dictionary:
	if carried[player].is_empty():
		return _fail("You aren't carrying any %s" % Tuning.creatures())
	if not buildings.has(id):
		return _fail("Nothing to put it in")
	var building := buildings[id]
	for i in range(carried[player].size() - 1, -1, -1):
		if building.can_accept(self, carried[player][i]):
			building.accept(self, carried[player].pop_at(i))
			return _done()
	return _fail("It won't fit in there")


# Fallback, so nobody gets stuck

## Greys that could still be used, everywhere except inside nests.
func usable_greys() -> int:
	var total := 0
	for looks: Array in carried.values():
		total += looks.filter(is_grey).size()
	for building: Building in buildings.values():
		total += building.contents().filter(is_grey).size()
	for pipe: Pipe in pipes.values():
		total += Array(pipe.looks()).filter(is_grey).size()
	return total


func _respawn_if_stuck() -> void:
	var nests := buildings.values().filter(func(b: Building) -> bool: return b is Nest)
	var waiting := 0
	for nest: Nest in nests:
		if nest.count > 0:
			return
		waiting += nest.hand_only
	if nests.is_empty() or waiting >= Tuning.value("fallback", "max_respawned"):
		return
	if usable_greys() < Tuning.value("fallback", "minimum_greys"):
		nests[0].hand_only += 1


# Helpers

func _add_building(kind: String, pos: Vector3, yaw: float) -> Building:
	var building := Building.create(kind)
	building.id = _new_id()
	building.pos = pos
	building.yaw = yaw
	if building is Vacuum:
		building.nest_id = _nest_beside(pos, yaw)
		building.imports = RateMeter.new(clock.steps_per_bar())
		building.exports = RateMeter.new(clock.steps_per_bar())
	if building is Vat:
		building.imports = RateMeter.new(clock.steps_per_bar())
	if building is Machine:
		building.setup(clock)
	buildings[building.id] = building
	_link_rows()
	building_added.emit(building)
	return building


## Machines standing exactly side by side, facing the same way, form a row.
func _row_neighbors(kind: String, pos: Vector3, yaw: float) -> Array[Machine]:
	var found: Array[Machine] = []
	if Tuning.building(kind, "role", "") != "machine":
		return found
	var width: float = Tuning.building(kind, "size").x
	var beside := Vector3(width, 0, 0).rotated(Vector3.UP, yaw)
	for other: Building in buildings.values():
		if other is Machine and absf(angle_difference(other.yaw, yaw)) < 0.01:
			if other.pos.distance_to(pos + beside) < 0.02 or other.pos.distance_to(pos - beside) < 0.02:
				found.append(other)
	return found


func _link_rows() -> void:
	var seen := {}
	for building: Building in buildings.values():
		if not building is Machine or seen.has(building.id):
			continue
		var row: Array[int] = [building.id]
		seen[building.id] = true
		var i := 0
		while i < row.size():
			var member := buildings[row[i]]
			for side in _row_neighbors(member.kind, member.pos, member.yaw):
				if not seen.has(side.id):
					seen[side.id] = true
					row.append(side.id)
			i += 1
		for id in row:
			buildings[id].row = row


func _nest_beside(pos: Vector3, yaw: float) -> int:
	var size: Vector2 = Tuning.building("vacuum", "size")
	for other: Building in buildings.values():
		if other is Nest and Footprint.gap(pos, yaw, size, other.pos, other.yaw, Tuning.building("nest", "size")) <= Tuning.building("vacuum", "nest_reach"):
			return other.id
	return 0


func _port_type(end: Array) -> String:
	return Building.ports_of(buildings[end[0]].kind)[end[1]].type


func _new_id() -> int:
	_next_id += 1
	return _next_id - 1


func _done(id := 0) -> Dictionary:
	return {"ok": true, "error": "", "id": id}


func _fail(error: String) -> Dictionary:
	return {"ok": false, "error": error, "id": 0}
