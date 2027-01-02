class_name Controls
extends RefCounted
## Every key, in one place.

const KEYS := {
	"forward": KEY_W, "back": KEY_S, "left": KEY_A, "right": KEY_D,
	"jump": KEY_SPACE, "sprint": KEY_SHIFT, "snap": KEY_CTRL,
	"use": KEY_E, "put": KEY_F, "rotate": KEY_R, "remove": KEY_X,
	"inventory": KEY_TAB, "edit": KEY_Q, "copy": KEY_C, "paste": KEY_V,
	"slot_1": KEY_1, "slot_2": KEY_2, "slot_3": KEY_3, "slot_4": KEY_4, "slot_5": KEY_5,
	"slot_6": KEY_6, "slot_7": KEY_7, "slot_8": KEY_8, "slot_9": KEY_9,
	"reload_sounds": KEY_P,
	"help": KEY_F1, "stats": KEY_F3, "debug_refill": KEY_K, "debug_empty": KEY_L, "debug_vat": KEY_O,
}
const HELP := """WASD  move      Shift  run      Space  jump
1 to 9  hotbar      Hold Tab  inventory
E  grab from a nest      F  put back
Scanner:  Hold Q  edit      C  copy      V  paste
Build tool:  Wheel  choose      Click  place
R  turn      Ctrl  snap to grid      X  remove
Right click  cancel a pipe
Esc  free the mouse      F1  hide this      F3  stats
Testing:  K  refill nests      L  empty nests
O  nearly fill the vat      P  reload sounds and sky"""


static func setup() -> void:
	for action: String in KEYS:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
			var event := InputEventKey.new()
			event.physical_keycode = KEYS[action]
			InputMap.action_add_event(action, event)
