class_name Tuning
extends RefCounted
## Reads the numbers in data/. Nothing else opens those files.

static var _files := {}


static func value(section: String, key: String) -> Variant:
	return _file("tuning").get_value(section, key)


static func building(kind: String, key: String, default: Variant = null) -> Variant:
	return _file("buildings").get_value(kind, key, default)


static func building_kinds() -> PackedStringArray:
	return _file("buildings").get_sections()


static func item(id: String, key: String) -> Variant:
	return _file("items").get_value(id, key)


static func item_name(id: String) -> String:
	return item(id, "name").format({"creatures": creatures()})


static func sky(section: String, key: String) -> Variant:
	return _file("sky").get_value(section, key)


static func map(key: String) -> Variant:
	return _file("map").get_value("map", key)


static func creatures(count := 2) -> String:
	return value("names", "creature" if count == 1 else "creatures")


## Reads a file again, so changes to it show up while the game runs. If it has a typo,
## the old numbers stay and this returns false.
static func reread(file_name: String, folder := "res://data/") -> bool:
	var file := ConfigFile.new()
	if file.load(folder + file_name + ".cfg") != OK:
		return false
	_files[file_name] = file
	return true


static func _file(file_name: String) -> ConfigFile:
	if not _files.has(file_name):
		var file := ConfigFile.new()
		var error := file.load("res://data/%s.cfg" % file_name)
		assert(error == OK, "Could not read data/%s.cfg" % file_name)
		_files[file_name] = file
	return _files[file_name]
