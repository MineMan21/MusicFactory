extends SceneTree
## Lists the sounds inside every soundfont in assets/sounds.
## Run: godot --headless --path . -s res://tools/list_presets.gd


func _initialize() -> void:
	for file in DirAccess.get_files_at(SoundBank.FOLDER):
		if file.get_extension().to_lower() != "sf2":
			continue
		var font := SoundFont.new()
		if font.load_file(SoundBank.FOLDER + file) != OK:
			print("\n%s: can't be read as a soundfont" % file)
			continue
		print("\n%s\n  bank  preset  name" % file)
		var presets := font.get_presets()
		presets.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return [a.bank, a.preset] < [b.bank, b.preset])
		for preset in presets:
			print("  %4d  %6d  %s" % [preset.bank, preset.preset, preset.name])
	quit()
