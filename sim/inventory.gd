class_name Inventory
extends RefCounted
## One player's slots. The first HOTBAR slots are the hotbar. "" is empty, and
## holding an empty slot means bare hands.

const HOTBAR := 9
const SIZE := 36

var slots: Array[String] = []


func _init() -> void:
	slots.resize(SIZE)
	slots.fill("")
	var start: Array = Tuning.item("start", "items")
	for i in start.size():
		slots[i] = start[i]


func swap(a: int, b: int) -> bool:
	if a < 0 or b < 0 or a >= SIZE or b >= SIZE:
		return false
	var held := slots[a]
	slots[a] = slots[b]
	slots[b] = held
	return true


## Shows a stack only while there's something in it. New stacks go in the
## inventory first, so they don't get in the way on the hotbar.
func show_stack(item: String, wanted: bool) -> void:
	var at := slots.find(item)
	if wanted and at < 0:
		at = slots.find("", HOTBAR)
		if at < 0:
			at = slots.find("")
		if at >= 0:
			slots[at] = item
	elif not wanted and at >= 0:
		slots[at] = ""
