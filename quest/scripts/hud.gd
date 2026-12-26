class_name Hud
extends Node3D
## Low in the view: whether the player counts as crouched, and how loud they are. The bar
## is full when the nearest guard hears it, so the same step fills it more the closer a
## guard is.

const SILENCE := 25.0  # dB, in an empty office
const WIDE := 0.2  # metres; it floats a metre away
const TALL := 0.018
const HEARD := 0.8  # where on the bar guards hear it
const DIM := Color(0.55, 0.6, 0.66, 0.75)
const LOW := Color(0.35, 0.85, 1.0)
const BACK := Color(0.03, 0.04, 0.06, 0.6)

var level := 0.0  # 0 to 1.25; a guard hears 1
var loudness := SILENCE  # dB
var crouched := false

var _mesh := ImmediateMesh.new()
var _number := Label3D.new()
var _word := Label3D.new()
var _shown := []


func _init() -> void:
	position = Vector3(0, -0.4, -1.0)
	rotation_degrees.x = -20
	visible = false
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.no_depth_test = true
	material.render_priority = 48
	var bars := MeshInstance3D.new()
	bars.mesh = _mesh
	bars.material_override = material
	bars.custom_aabb = AABB(Vector3(-0.3, -0.1, -0.1), Vector3(0.6, 0.2, 0.2))
	add_child(bars)
	for l: Label3D in [_number, _word]:
		l.font_size = 40
		l.pixel_size = 0.0006
		l.outline_size = 12
		l.outline_modulate = Color(0.04, 0.05, 0.07)
		l.no_depth_test = true
		l.render_priority = 50
		l.outline_render_priority = 49
		add_child(l)
	_number.position = Vector3(WIDE / 2.0 + 0.045, 0, 0)
	_word.position = Vector3(-WIDE / 2.0 - 0.02, -0.036, 0)


## How loud something is that can be heard `radius` metres away.
static func to_db(radius: float) -> float:
	return SILENCE if radius <= 0.0 else maxf(SILENCE, 30.0 + 40.0 * log(radius) / log(10.0))


## A noise that carries `radius` metres; `share` of 1 is just enough for the nearest guard.
func hear(radius: float, share: float) -> void:
	level = maxf(level, minf(share, 1.0 / HEARD))
	loudness = maxf(loudness, to_db(radius))


func update(delta: float, low: bool) -> void:
	crouched = low
	level = maxf(level - delta * 1.4, 0.0)
	loudness = move_toward(loudness, SILENCE, delta * 45.0)
	var now := [low, roundi(level * 100.0), roundi(loudness)]
	if now != _shown:
		_shown = now
		_draw()


func _draw() -> void:
	_number.text = "%d dB" % roundi(loudness)
	_word.text = "Crouched" if crouched else "Standing"
	_word.modulate = LOW if crouched else DIM
	_mesh.clear_surfaces()
	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var from := -WIDE / 2.0
	_box(from, WIDE, -TALL / 2.0, TALL, BACK)
	var fill := minf(level * HEARD, 1.0)
	if fill > 0.01:
		_box(from, WIDE * fill, -TALL / 2.0, TALL, Color(0.95, 0.12, 0.06) if level >= 1.0 else Color(1.0, 0.7, 0.15) if level > 0.6 else Color(0.3, 0.85, 0.45))
	_box(from + WIDE * HEARD - 0.001, 0.002, -TALL * 0.8, TALL * 1.6, Color(1, 1, 1, 0.9))
	# Someone standing, or crouching
	var ink := LOW if crouched else DIM
	var x := from - 0.02
	if crouched:
		_disc(Vector2(x + 0.005, 0.001), 0.0065, ink)
		_line(Vector2(x + 0.003, -0.006), Vector2(x - 0.008, -0.016), 0.0085, ink)
		_line(Vector2(x - 0.008, -0.017), Vector2(x + 0.006, -0.012), 0.006, ink)
		_line(Vector2(x + 0.006, -0.012), Vector2(x + 0.003, -0.024), 0.005, ink)
	else:
		_disc(Vector2(x, 0.018), 0.0065, ink)
		_line(Vector2(x, 0.01), Vector2(x, -0.007), 0.0105, ink)
		_line(Vector2(x - 0.0028, -0.006), Vector2(x - 0.0035, -0.024), 0.0045, ink)
		_line(Vector2(x + 0.0028, -0.006), Vector2(x + 0.0035, -0.024), 0.0045, ink)
	_mesh.surface_end()


func _corner(p: Vector2, c: Color) -> void:
	_mesh.surface_set_color(c)
	_mesh.surface_add_vertex(Vector3(p.x, p.y, 0))


func _quad(a: Vector2, b: Vector2, c: Vector2, d: Vector2, ink: Color) -> void:
	for p: Vector2 in [a, b, c, a, c, d]:
		_corner(p, ink)


func _box(x: float, w: float, y: float, h: float, ink: Color) -> void:
	_quad(Vector2(x, y), Vector2(x + w, y), Vector2(x + w, y + h), Vector2(x, y + h), ink)


func _line(a: Vector2, b: Vector2, wide: float, ink: Color) -> void:
	var off := (b - a).normalized().orthogonal() * wide / 2.0
	_quad(a - off, b - off, b + off, a + off, ink)


func _disc(at: Vector2, r: float, ink: Color) -> void:
	for i in 10:
		_corner(at, ink)
		_corner(at + Vector2.from_angle(TAU * i / 10.0) * r, ink)
		_corner(at + Vector2.from_angle(TAU * (i + 1) / 10.0) * r, ink)
