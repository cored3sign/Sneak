class_name Computer
extends Node3D
## The computer that somebody left on. Take hold of the mouse (grip) and move it, and pull
## the trigger to click; or point at the screen, or touch it. The password is on a note.

signal sounded(which: String, at: Vector3)
signal opened(what: String)

const SCREEN := Vector2(0.55, 0.309)
const AWAKE := 3.2  # metres; it sleeps when nobody is this close
const CAMERA_EVERY := 0.12  # seconds; the pictures of a security camera needn't be smooth
const REACH := Vector2(0.075, 0.06)  # how far the mouse goes from its middle

var desktop := Desktop.new()
var screen := RayButton.new()
var mouse := Grip.new()

var _level: Level
var _building: Building
var _ui := SubViewport.new()
var _view := SubViewport.new()
var _eye := Camera3D.new()
var _watching := ""
var _t := 0.0
var _is_on := false
var _last := Vector3.ZERO  # the hand on the mouse, in this desk's space
var _rest := Vector3.ZERO
var _figure: Node3D
var _glass := MeshInstance3D.new()


func setup(level: Level, building: Building, about: Dictionary) -> Computer:
	_level = level
	_building = building
	position = Level.to_place(about.at)
	rotation.y = deg_to_rad(about.turn)
	var back: float = -float(about.d) / 2.0 + 0.24
	_furnish(back)

	desktop.files = about.files
	for zone: String in about.cameras:
		desktop.cameras.append([zone, _name_of(zone)])
	desktop.sounded.connect(func(which: String) -> void: sounded.emit(which, global_position + Vector3(0, 0.25, 0)))
	desktop.watched.connect(_watch)
	_ui.size = Desktop.AREA
	_ui.disable_3d = true
	_ui.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_ui.add_child(desktop)
	desktop.draw.connect(func() -> void: _ui.render_target_update_mode = SubViewport.UPDATE_ONCE)  # only when something changed
	add_child(_ui)
	_view.size = Vector2i(360, 228)
	_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_view.positional_shadow_atlas_size = 0
	_eye.fov = 82.0
	_eye.near = 0.05
	_eye.far = 30.0
	_eye.cull_mask = 1  # not what's drawn in front of the player's own eyes
	_view.add_child(_eye)
	add_child(_view)
	desktop.view = _view.get_texture()

	var quad := QuadMesh.new()
	quad.size = SCREEN
	_glass.mesh = quad
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_texture = _ui.get_texture()
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	_glass.material_override = m
	_glass.position = Vector3(-0.06, 0.28, back - 0.012)
	add_child(_glass)
	screen.setup("", "", SCREEN.x, false, SCREEN.y)
	screen.reach = Puzzles.REACH
	screen.unseen()
	screen.position = _glass.position + Vector3(0, 0, 0.004)
	screen.pressed.connect(func(_v: String) -> void:
		desktop.point(_to_page(screen.spot))
		press())
	add_child(screen)

	_rest = Vector3(0.24, 0.012, back + 0.24)
	mouse.setup(Vector3(0.07, 0.05, 0.11))
	mouse.position = _rest
	mouse.on_take = func(hand: Hand) -> void: _last = to_local(hand.palm)
	mouse.on_hold = _move_mouse
	add_child(mouse)
	return self


func _name_of(zone: String) -> String:
	if zone.begins_with("hall"):
		return "Corridor %s" % zone.substr(4)
	for r: Dictionary in _level.data.rooms:
		if r.id == zone:
			return "%s %s" % [zone, r.get("name", "")]
	return zone


func _furnish(back: float) -> void:
	_figure = Node3D.new()
	add_child(_figure)
	var dark := Shapes.paint(Color(0.1, 0.105, 0.115), 0.2)
	Shapes.boxes(_figure, [
		[Vector3(0.22, 0.015, 0.18), Vector3(-0.06, 0.0075, back - 0.03)], [Vector3(0.05, 0.16, 0.025), Vector3(-0.06, 0.08, back - 0.058)],
		[Vector3(0.58, 0.34, 0.035), Vector3(-0.06, 0.28, back - 0.0325)], [Vector3(0.4, 0.018, 0.12), Vector3(-0.06, 0.009, back + 0.2)],
	], dark)
	var keys := []
	for row in 4:
		for i in 13:
			keys.append([Vector3(0.024, 0.006, 0.02), Vector3(-0.06 + (i - 6) * 0.0285 + (row % 2) * 0.004, 0.02, back + 0.16 + row * 0.0265)])
	Shapes.boxes(_figure, keys, Shapes.paint(Color(0.3, 0.32, 0.34), 0.15))
	Shapes.block(_figure, Vector3(0.23, 0.003, 0.19), Shapes.paint(Color(0.16, 0.22, 0.3), 0.02), Vector3(0.24, 0.0015, back + 0.24))
	var body := Shapes.paint(Color(0.8, 0.8, 0.78), 0.3)
	Shapes.block(mouse, Vector3(0.062, 0.022, 0.108), body, Vector3(0, 0.002, 0), 0.01)
	Shapes.block(mouse, Vector3(0.05, 0.014, 0.076), body, Vector3(0, 0.014, 0.008), 0.007)
	Shapes.boxes(mouse, [[Vector3(0.0016, 0.004, 0.046), Vector3(0, 0.0125, -0.03)], [Vector3(0.05, 0.004, 0.0016), Vector3(0, 0.0195, -0.006)], [Vector3(0.007, 0.008, 0.016), Vector3(0, 0.0125, -0.038)]], dark)
	mouse.glow = func(on: bool) -> void: body.set_shader_parameter("alight", 0.5 if on else 0.0)
	# The secret, for everyone to see
	var note := Node3D.new()
	note.position = Vector3(0.19, 0.165, back - 0.008)
	note.rotation.z = -0.09
	_figure.add_child(note)
	Shapes.block(note, Vector3(0.085, 0.085, 0.001), Shapes.paint(Color(0.98, 0.86, 0.32), 0.02, 0.35))
	var ink := Shapes.label(note, "password:\npassword", Vector3(0, 0, 0.0012), 0.0155, Color(0.1, 0.12, 0.35))
	ink.line_spacing = -6
	light()


func light() -> void:
	Models.light(_figure, _building.light_at(global_position if is_inside_tree() else position) * 0.9 + Vector3.ONE * 0.12)


## From metres on the glass to a place on the page.
static func _to_page(p: Vector2) -> Vector2:
	return Vector2(p.x / SCREEN.x + 0.5, 0.5 - p.y / SCREEN.y) * Desktop.AREA


func _move_mouse(hand: Hand, _delta: float) -> void:
	var now := to_local(hand.palm)
	var by := now - _last
	_last = now
	if absf(now.y - _rest.y) > 0.3 or now.distance_to(_rest) > 0.6:
		mouse.drop()
		return
	desktop.point(desktop.cursor + Vector2(by.x, by.z) * 3600.0)
	mouse.position.x = clampf(mouse.position.x + by.x, _rest.x - REACH.x, _rest.x + REACH.x)
	mouse.position.z = clampf(mouse.position.z + by.z, _rest.z - REACH.y, _rest.z + REACH.y)
	if hand.just_pinched:
		hand.pulse(0.4, 0.01)
		press()


func press() -> void:
	var before := [desktop.page, desktop.window]
	desktop.click()
	if [desktop.page, desktop.window] != before and desktop.window != "":
		opened.emit(desktop.window)


## A camera hangs in the corner of its room, or looks along its corridor.
func _watch(zone: String) -> void:
	_watching = zone
	for z: Dictionary in _level.data.get("zones", []):
		if z.id != zone:
			continue
		var best: Array = z.rects[0]
		for r: Array in z.rects:
			if r[2] * r[3] > best[2] * best[3]:
				best = r
		var r := Rect2(best[0], best[1], best[2], best[3])
		var mid := r.get_center()
		var corners := [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
		var from := Vector2.ZERO
		var clear := -INF
		for c: Vector2 in corners:  # the one with nothing tall in front of it
			var p := c.move_toward(mid, 0.35)
			var seen := 0.0
			for q: Vector2 in corners + [mid]:
				var to := q.lerp(mid, 0.25)
				seen += 1.0 if _level.sees(Vector3(p.x, 2.45, p.y), Vector3(to.x, 0.9, to.y)) else 0.0
			if zone == _level.data.get("captive", {}).get("room", ""):
				var who: Array = _level.data.captive.at
				seen += 4.0 if _level.sees(Vector3(p.x, 2.45, p.y), Vector3(who[0], 1.1, who[2])) else 0.0
			if seen > clear:
				clear = seen
				from = p
		var at := Vector3(from.x, 2.5, from.y)
		_eye.look_at_from_position(at, Vector3(mid.x, 0.9, mid.y))
		_t = 0.0


func update(delta: float, head: Vector3) -> void:
	var near := head.distance_to(global_position + Vector3(0, 0.3, 0)) < AWAKE
	if near != _is_on:
		_is_on = near
		desktop.queue_redraw()
	if not near:
		return
	if screen.pointed and mouse.held_by == null:
		desktop.point(_to_page(screen.spot))
	if desktop.window == "eyespy" and _watching != "":
		_t -= delta
		if _t <= 0.0:
			_t = CAMERA_EVERY
			_view.render_target_update_mode = SubViewport.UPDATE_ONCE
			desktop.queue_redraw()
