class_name Controls
extends RefCounted
## Every key, in one place.

const KEYS := {
	"forward": KEY_W, "back": KEY_S, "left": KEY_A, "right": KEY_D,
	"jump": KEY_SPACE, "sprint": KEY_SHIFT, "snap": KEY_CTRL,
	"use": KEY_E, "put": KEY_F, "rotate": KEY_R, "remove": KEY_X,
	"slot_1": KEY_1, "slot_2": KEY_2, "test_rhythm": KEY_T, "reload_sounds": KEY_P,
	"help": KEY_F1, "stats": KEY_F3, "debug_refill": KEY_K, "debug_empty": KEY_L,
}
const HELP := """WASD  move      Shift  run      Space  jump
1  hands      2  build tool
E  grab from a nest      F  put back
Build tool:  Wheel  choose      Click  place
R  turn      Ctrl  snap to grid      X  remove
Right click  cancel a pipe
At an instrument, with hands:  Wheel  note      T  rhythm
Esc  free the mouse      F1  hide this      F3  stats
Testing:  K  refill nests      L  empty nests      P  reload sounds"""


static func setup() -> void:
	for action: String in KEYS:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
			var event := InputEventKey.new()
			event.physical_keycode = KEYS[action]
			InputMap.action_add_event(action, event)
