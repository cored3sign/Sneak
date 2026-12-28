class_name Settings
extends RefCounted
## What the player chose in the Grab menu. It's kept for the next time.

static var path := "user://settings.cfg"
static var comfort := true  # no walking with the stick, only jumps


## Up to 0.8.0 comfort mode was off unless chosen, and saved as "comfort". That doesn't
## count any more: only who turned it off since then walks with the stick.
static func read() -> void:
	var file := ConfigFile.new()
	comfort = file.load(path) != OK or not bool(file.get_value("player", "stick_walks", false))


static func save() -> void:
	var file := ConfigFile.new()
	file.set_value("player", "stick_walks", not comfort)
	file.save(path)
