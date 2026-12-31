class_name NoteNames
extends RefCounted
## Turns MIDI numbers into names like "A3" and back. Sharps only (Part 3 default).

const NAMES: Array[String] = ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"]


static func of(midi: int) -> String:
	return "%s%d" % [NAMES[posmod(midi, 12)], floori(midi / 12.0) - 1]


## Returns -1 if it isn't a note name.
static func parse(text: String) -> int:
	text = text.strip_edges().to_upper()
	var split := 2 if text.length() > 1 and text[1] == "#" else 1
	var index := NAMES.find(text.left(split))
	var octave := text.substr(split)
	return (octave.to_int() + 1) * 12 + index if index >= 0 and octave.is_valid_int() else -1
