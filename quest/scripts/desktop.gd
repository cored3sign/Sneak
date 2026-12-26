class_name Desktop
extends Control
## What's on the screen of the computer that works: a password, then a desktop with files
## to open and EyeSpy, which shows the security cameras. Drawn by hand, 640 by 360.

signal watched(zone: String)  # another camera, or "" for none
signal sounded(which: String)

const AREA := Vector2(640, 360)
const INK := Color(0.07, 0.09, 0.13)
const PALE := Color(0.95, 0.96, 0.98)
const BLUE := Color(0.16, 0.42, 0.85)
const KEYS := ["qwertyuiop", "asdfghjkl", "zxcvbnm"]

var files: Array = []  # [{ name, text }]
var cameras: Array = []  # [[zone, name], ...]
var password := "password"
var page := "login"  # login | desktop
var window := ""  # "", "file" or "eyespy"
var cursor := Vector2(320, 120)
var typed := ""
var view: Texture2D  # what the camera sees
var camera := 0

var _open := 0  # which file
var _chosen := ""
var _wrong := false
var _spots := []  # [Rect2, what], the last ones on top
var _font := ThemeDB.fallback_font
var _clock := "03:14"


func _init() -> void:
	size = AREA
	clip_contents = true


## Moves the arrow. True if it looks different now.
func point(at: Vector2) -> bool:
	at = at.clamp(Vector2.ZERO, AREA - Vector2.ONE)
	if at.distance_to(cursor) < 0.8:
		return false
	cursor = at
	queue_redraw()
	return true


## Presses the mouse where the arrow is.
func click() -> void:
	var what := at_cursor()
	sounded.emit("tap")
	if what.begins_with("key:"):
		_type(what.substr(4))
	elif what == "close":
		_shut()
	elif what.begins_with("camera:"):
		camera = int(what.substr(7))
		watched.emit(cameras[camera][0])
	elif what.begins_with("file:") or what in ["eyespy", "trash"]:
		if _chosen == what:
			_start(what)
		else:
			_chosen = what
	elif window == "":
		_chosen = ""
	queue_redraw()


func at_cursor() -> String:
	for i in range(_spots.size() - 1, -1, -1):
		if _spots[i][0].has_point(cursor):
			return _spots[i][1]
	return ""


## The middle of something on the screen, for tests and pictures.
func where(what: String) -> Vector2:
	for s: Array in _spots:
		if s[1] == what:
			return s[0].get_center()
	return Vector2.INF


func _type(key: String) -> void:
	_wrong = false
	match key:
		"back": typed = typed.left(-1)
		"enter":
			if typed.to_lower() == password:
				page = "desktop"
				sounded.emit("boot-up")
			else:
				_wrong = true
				sounded.emit("wrong")
			typed = ""
		_:
			if typed.length() < 14:
				typed += key


func _start(what: String) -> void:
	_chosen = ""
	if what == "eyespy":
		window = "eyespy"
		if not cameras.is_empty():
			watched.emit(cameras[camera][0])
	elif what == "trash":
		window = "trash"
	else:
		_open = int(what.substr(5))
		window = "file"


func _shut() -> void:
	if window == "eyespy":
		watched.emit("")
	window = ""


# ------------------------------------------------------------------ drawing

func _say(at: Vector2, text: String, high: int, color := INK, wide := -1.0, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	draw_string(_font, at, text, align, wide, high, color)


func _box(r: Rect2, color: Color, round_by := 6) -> void:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.set_corner_radius_all(round_by)
	draw_style_box(s, r)


func _draw() -> void:
	_spots.clear()
	_draw_wallpaper()
	if page == "login":
		_draw_login()
	else:
		_draw_desktop()
	var c := cursor
	var arrow := PackedVector2Array([c, c + Vector2(0, 19), c + Vector2(4.5, 15), c + Vector2(8, 22), c + Vector2(11, 20.5), c + Vector2(7.7, 13.8), c + Vector2(13.5, 13.5)])
	draw_colored_polygon(arrow, Color.WHITE)
	arrow.append(c)
	draw_polyline(arrow, Color.BLACK, 1.2, true)


func _draw_wallpaper() -> void:
	var top := Color(0.13, 0.22, 0.38)
	var low := Color(0.45, 0.6, 0.7)
	draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(640, 0), Vector2(640, 360), Vector2(0, 360)]), PackedColorArray([top, top, low, low]))
	for layer in 3:
		var hill := PackedVector2Array([Vector2(0, 360)])
		for i in 33:
			var x := i * 20.0
			hill.append(Vector2(x, 235 + layer * 38 + sin(x * 0.011 + layer * 2.1) * 26 + sin(x * 0.027 + layer) * 11))
		hill.append(Vector2(640, 360))
		draw_colored_polygon(hill, [Color(0.28, 0.42, 0.52), Color(0.18, 0.33, 0.38), Color(0.1, 0.23, 0.25)][layer])


func _draw_login() -> void:
	_box(Rect2(190, 14, 260, 112), PALE, 10)
	draw_circle(Vector2(230, 46), 19, Color(0.62, 0.68, 0.76))
	draw_circle(Vector2(230, 41), 7, PALE)
	draw_circle(Vector2(230, 57), 10.5, PALE)
	_say(Vector2(262, 44), "Front desk", 19)
	_say(Vector2(262, 62), "Type the password", 13, Color(0.35, 0.38, 0.45))
	_box(Rect2(206, 76, 228, 30), Color.WHITE, 5)
	draw_rect(Rect2(206, 76, 228, 30), Color(0.55, 0.6, 0.7), false, 1.5)
	_say(Vector2(216, 98), "•".repeat(typed.length()) + "|", 20)
	if _wrong:
		_say(Vector2(206, 121), "Wrong. Hint: it’s the obvious one.", 12, Color(0.75, 0.1, 0.08))
	for row in 3:
		var wide: float = 56.0
		var from: float = (640.0 - KEYS[row].length() * wide) / 2.0
		for i in KEYS[row].length():
			_key(Rect2(from + i * wide + 2, 140 + row * 53, wide - 4, 49), KEYS[row][i], KEYS[row][i])
	_key(Rect2(174, 301, 122, 47), "back", "Delete")
	_key(Rect2(304, 301, 162, 47), "enter", "Log in")


func _key(r: Rect2, value: String, text: String) -> void:
	var on := r.has_point(cursor)
	_box(r, BLUE if on else Color(0.93, 0.94, 0.96, 0.95), 7)
	_say(Vector2(r.position.x, r.get_center().y + 8), text, 22 if text.length() == 1 else 18, Color.WHITE if on else INK, r.size.x, HORIZONTAL_ALIGNMENT_CENTER)
	_spots.append([r, "key:" + value])


func _draw_desktop() -> void:
	var icons := []
	for i in files.size():
		icons.append(["file:%d" % i, files[i].name])
	icons.append(["eyespy", "EyeSpy"])
	icons.append(["trash", "Trash"])
	for i in icons.size():
		var r := Rect2(12 + i / 3 * 104, 12 + i % 3 * 104, 98, 98)
		var on := window == "" and r.has_point(cursor)
		if _chosen == icons[i][0] or on:
			_box(r, Color(1, 1, 1, 0.32 if _chosen == icons[i][0] else 0.14), 8)
		_icon(icons[i][0], r.position + Vector2(49, 40))
		_say(Vector2(r.position.x + 1, r.position.y + 87), icons[i][1], 13, Color(0, 0, 0, 0.6), 98, HORIZONTAL_ALIGNMENT_CENTER)
		_say(Vector2(r.position.x, r.position.y + 86), icons[i][1], 13, Color.WHITE, 98, HORIZONTAL_ALIGNMENT_CENTER)
		if window == "":
			_spots.append([r, icons[i][0]])
	_box(Rect2(0, 334, 640, 26), Color(0.05, 0.08, 0.12, 0.85), 0)
	_say(Vector2(12, 352), "Double-click to open", 13, Color(0.75, 0.8, 0.88))
	_say(Vector2(560, 352), _clock, 13, Color.WHITE, 68, HORIZONTAL_ALIGNMENT_RIGHT)
	match window:
		"file":
			var r := _window(Rect2(150, 24, 400, 290), files[_open].name)
			draw_multiline_string(_font, r.position + Vector2(16, 26), files[_open].text, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 30, 19, -1, INK)
		"trash":
			var r := _window(Rect2(190, 80, 300, 150), "Trash")
			_say(r.position + Vector2(0, 62), "Six drafts of “I quit”.", 18, INK, r.size.x, HORIZONTAL_ALIGNMENT_CENTER)
		"eyespy": _draw_eyespy()


func _icon(what: String, at: Vector2) -> void:
	if what == "eyespy":
		_box(Rect2(at - Vector2(26, 26), Vector2(52, 52)), Color(0.12, 0.13, 0.17), 11)
		draw_circle(at, 18, PALE)
		draw_circle(at, 11, Color(0.8, 0.13, 0.1))
		draw_circle(at, 5, Color.BLACK)
		draw_circle(at + Vector2(-4, -5), 2.5, Color.WHITE)
	elif what == "trash":
		draw_colored_polygon(PackedVector2Array([at + Vector2(-16, -14), at + Vector2(16, -14), at + Vector2(12, 25), at + Vector2(-12, 25)]), Color(0.78, 0.82, 0.88))
		_box(Rect2(at + Vector2(-20, -21), Vector2(40, 6)), Color(0.88, 0.91, 0.95), 3)
	else:
		_box(Rect2(at - Vector2(19, 25), Vector2(38, 50)), Color.WHITE, 3)
		for i in 5:
			draw_rect(Rect2(at + Vector2(-13, -15 + i * 8), Vector2(26 if i % 2 == 0 else 18, 2.5)), Color(0.6, 0.65, 0.72))


## A window with a title and a cross. Returns what's left for its contents.
func _window(r: Rect2, title: String) -> Rect2:
	_box(r.grow(1.5), Color(0, 0, 0, 0.45), 9)
	_box(r, PALE, 8)
	_box(Rect2(r.position, Vector2(r.size.x, 34)), Color(0.2, 0.24, 0.32), 8)
	_say(r.position + Vector2(14, 23), title, 16, Color.WHITE)
	var cross := Rect2(r.end.x - 44, r.position.y, 44, 34)
	_box(cross, Color(0.85, 0.18, 0.13) if cross.has_point(cursor) else Color(0.6, 0.16, 0.13), 8)
	var c := cross.get_center()
	for s: float in [-1.0, 1.0]:
		draw_line(c + Vector2(-6, -6 * s), c + Vector2(6, 6 * s), Color.WHITE, 2.5, true)
	_spots.append([cross, "close"])
	return Rect2(r.position + Vector2(0, 34), r.size - Vector2(0, 34))


func _draw_eyespy() -> void:
	var r := _window(Rect2(20, 10, 600, 320), "EyeSpy")
	draw_rect(Rect2(r.position + Vector2(150, 0), Vector2(450, 286)), Color.BLACK)
	for i in cameras.size():
		var b := Rect2(r.position + Vector2(7, 8 + i * 45), Vector2(136, 40))
		var on := b.has_point(cursor)
		_box(b, BLUE if i == camera else Color(0.8, 0.86, 0.96) if on else Color(0.87, 0.89, 0.92), 6)
		_say(b.position + Vector2(10, 26), cameras[i][1], 14, Color.WHITE if i == camera else INK, 122)
		_spots.append([b, "camera:%d" % i])
	if view:
		draw_texture_rect(view, Rect2(r.position + Vector2(150, 0), Vector2(450, 286)), false)
	var at := r.position + Vector2(162, 22)
	draw_circle(at + Vector2(3, -5), 5, Color(0.95, 0.12, 0.08))
	_say(at + Vector2(14, 0), "Live", 15, Color.WHITE)
	if not cameras.is_empty():
		_say(r.position + Vector2(160, 276), "Camera %d   %s" % [camera + 1, cameras[camera][1]], 14, Color(1, 1, 1, 0.9))
