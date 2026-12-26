class_name Servers
## The address of a server on the internet: typed in the headset and kept there, or put in
## quest/server.txt by whoever built the app. A typed one comes first.

static var path := "user://server.cfg"  # tests use another file


## "wss://host" from an address as people type it, or "" if it can't be one. Only secure
## addresses count; servers on home Wi-Fi are found without one.
static func clean(text: String) -> String:
	if text.contains("http://") or text.contains("ws://"):
		return ""
	var host := text.strip_edges().to_lower().trim_prefix("https://").trim_prefix("wss://").get_slice("/", 0)
	var shape := RegEx.create_from_string("^([a-z0-9]([a-z0-9-]*[a-z0-9])?\\.)+[a-z][a-z0-9-]*[a-z0-9]$")
	return "wss://" + host if shape.search(host) else ""


static func current() -> String:
	var typed := saved()
	return typed if typed != "" else built_in()


static func built_in() -> String:
	return clean(FileAccess.get_file_as_string("res://server.txt") if FileAccess.file_exists("res://server.txt") else "")


static func saved() -> String:
	var file := ConfigFile.new()
	return clean(file.get_value("server", "address", "")) if file.load(path) == OK else ""


static func save(base: String) -> void:
	var file := ConfigFile.new()
	file.set_value("server", "address", base)
	file.save(path)


static func forget() -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
