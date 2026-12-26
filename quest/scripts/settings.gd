class_name Settings
extends RefCounted
## What the player chose in the Grab menu. It's kept for the next time.

static var path := "user://settings.cfg"
static var comfort := false  # no walking with the stick, only jumps


static func read() -> void:
	var file := ConfigFile.new()
	comfort = file.load(path) == OK and bool(file.get_value("player", "comfort", false))


static func save() -> void:
	var file := ConfigFile.new()
	file.set_value("player", "comfort", comfort)
	file.save(path)
