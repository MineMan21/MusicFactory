class_name Vat
extends Building
## Where colorful Murmurs gather until there are enough. Then the show starts, on
## the beat. It never stops taking arrivals, so the music doesn't stall.

## Cues are announced this many steps early, so their sounds are on time.
const LEAD := Machine.LEAD
## The show, in steps from its first bar.
const SQUISH := 16
const RAISED := 26
const BOTTLE := 28
const COUNTDOWN := [36, 40, 44]
const LAUNCH := 48
const DONE := 64
## Sound for each moment. These are the names in the sound map.
const CUES := {0: "roll", SQUISH: "squish", BOTTLE: "pop", 36: "tick", 40: "tick", 44: "tick", LAUNCH: "launch"}
const NEVER := -100000

## When each one inside arrived, and through which port. Matches store.
var joined: Array[int] = []
var doors: Array[int] = []
var show_start: int = NEVER
var showing := false
var imports: RateMeter


func can_accept(world: World, look: int) -> bool:
	return not world.is_grey(look)


func accept(world: World, look: int) -> void:
	store.append(look)
	joined.append(world.step)
	doors.append(_next_in)
	imports.add()


func tick(world: World) -> void:
	imports.next_step()
	if not showing and store.size() >= world.goal():
		showing = true
		show_start = world.clock.next_bar_step(world.step + LEAD)
	if not showing:
		return
	var soon := world.step + LEAD
	if CUES.has(soon - show_start):
		world.cue_decided.emit(self, soon, CUES[soon - show_start])
	match world.step - show_start:
		SQUISH:
			var count := store.size()
			store.clear()
			joined.clear()
			doors.clear()
			world.finish_goal(count)
			world.show_moment.emit(self, "squish", count)
		LAUNCH:
			world.bottles += 1
			world.show_moment.emit(self, "launch", 0)
		DONE:
			showing = false
			world.show_moment.emit(self, "done", 0)


## True between the squish and the end of the show, when the next goal appears.
func is_goal_hidden(world: World) -> bool:
	return showing and world.step >= show_start + SQUISH


func status(world: World) -> String:
	for pipe_id in pipes:
		var pipe: Pipe = world.pipes.get(pipe_id)
		if pipe and pipe.has_arrival() and world.is_grey(pipe.front_look()):
			return "Only colorful %s can join the party" % Tuning.creatures()
	return ""
