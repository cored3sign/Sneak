class_name RayButton
extends MeshInstance3D
## A button. Point at it and pull the trigger, or touch it with a fingertip. Buttons in
## the building have a `reach`, so they can only be used from close by.

signal pressed(value: String)

const BLUE := Color(0.05, 0.3, 0.72)

static var all: Array[RayButton] = []  # every button in the scene
static var close: Array[RayButton] = []  # those that could be used from here, see gather()

var value := ""
var note := -1  # its place in a row of choices, for its sound
var quiet := false  # a panel's backing: it stops the ray, and does nothing
var reach := INF  # metres
var touch := true  # a fingertip can press it
var key := false  # moves when pressed
var size := Vector2(0.07, 0.055)
var spot := Vector2.ZERO  # where on it somebody last pointed or pressed
var pointed := false

var _material: ShaderMaterial
var _label := Label3D.new()
var _strong := false
var _paint: Variant = null  # its own [fill, text] colors, instead of black and white


## There are hundreds in a building, so only those near by are looked at every frame.
static func gather(head: Vector3) -> void:
	close.clear()
	for b in all:
		if b.is_visible_in_tree() and (b.reach == INF or b.global_position.distance_squared_to(head) < 9.0):
			close.append(b)


func setup(text: String, v: String, width := 0.07, strong := false, height := 0.055) -> RayButton:
	value = v
	size = Vector2(width, height)
	_strong = strong
	var quad := QuadMesh.new()
	quad.size = size
	mesh = quad
	_material = ShaderMaterial.new()
	_material.shader = preload("res://shaders/button.gdshader")
	_material.set_shader_parameter("size", size)
	material_override = _material
	_label.text = text
	_label.font_size = 52
	_label.pixel_size = 0.00045
	_label.outline_size = 0
	_label.modulate = Color.WHITE if strong else Color(0.05, 0.05, 0.05)
	_label.position.z = 0.001
	add_child(_label)
	hover(false)
	return self


## Something drawn by others that can be pointed at and pressed. (This renderer ignores
## `transparency`, so it has no shape at all.)
func unseen() -> RayButton:
	mesh = null
	_label.visible = false
	return self


## The white card behind a panel's buttons. Pointing at it doesn't draw.
static func backing(area: Vector2, at: Vector2) -> RayButton:
	var card := RayButton.new().setup("", "", area.x, false, area.y)
	card.quiet = true
	card._material.set_shader_parameter("fill", Color.WHITE)
	card.position = Vector3(at.x, at.y, -0.006)
	var edge := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = area + Vector2.ONE * 0.005
	edge.mesh = quad
	var material := card._material.duplicate() as ShaderMaterial
	material.set_shader_parameter("size", quad.size)
	material.set_shader_parameter("fill", Color(0.04, 0.04, 0.04))
	edge.material_override = material
	edge.position.z = -0.002
	card.add_child(edge)
	return card


## Gives a button its own colors, for choosing a color.
func paint(fill: Color, text: Color) -> void:
	_paint = [fill, text]
	hover(false)


func say(text: String) -> void:
	_label.text = text


func text_size(font_size: int, pixel := 0.00045) -> RayButton:
	_label.font_size = font_size
	_label.pixel_size = pixel
	return self


## True if the pen tip has just gone through the front of this button.
func poke(from: Vector3, to: Vector3) -> bool:
	if quiet or not touch or not is_visible_in_tree():
		return false
	var inv := global_transform.affine_inverse()
	var a := inv * from
	var b := inv * to
	if a.z <= 0.0 or b.z > 0.0:
		return false
	var p := a.lerp(b, a.z / (a.z - b.z))
	if absf(p.x) >= size.x / 2.0 or absf(p.y) >= size.y / 2.0:
		return false
	spot = Vector2(p.x, p.y)
	return true


## Makes it a real key, with sides, that goes in when it's pressed.
func thick(depth: float, color: Color) -> RayButton:
	key = true
	Shapes.block(self, Vector3(size.x - 0.002, size.y - 0.002, depth), Shapes.paint(color, 0.1), Vector3(0, 0, -depth / 2.0 - 0.0005))
	return self


func sink() -> void:
	if not key:
		return
	var out := position
	if has_meta("out"):
		out = get_meta("out")
	set_meta("out", out)
	var t := create_tween()
	t.tween_property(self, "position", out - transform.basis.z.normalized() * 0.008, 0.03)
	t.tween_property(self, "position", out, 0.12)


## Metres from a point to its face.
func away(from: Vector3) -> float:
	var p := global_transform.affine_inverse() * from
	return p.distance_to(Vector3(clampf(p.x, -size.x / 2.0, size.x / 2.0), clampf(p.y, -size.y / 2.0, size.y / 2.0), 0.0))


func _enter_tree() -> void:
	all.append(self)


func _exit_tree() -> void:
	all.erase(self)
	close.erase(self)


func is_strong() -> bool:
	return _strong


func set_strong(on: bool) -> void:
	_strong = on
	hover(false)


func hover(on: bool) -> void:
	pointed = on
	if quiet:
		return
	var fill := Color(0.07, 0.07, 0.07) if _strong else Color(0.93, 0.93, 0.93)
	var text := Color.WHITE if _strong else Color(0.05, 0.05, 0.05)
	if _paint:
		fill = _paint[0]
		text = _paint[1]
	if on:
		fill = BLUE  # blue always means "you're touching this"
		text = Color.WHITE
	_label.modulate = text
	_material.set_shader_parameter("fill", fill)


## Distance along the ray to this button, or -1 if the ray misses it.
func hit(from: Vector3, dir: Vector3) -> float:
	if not is_visible_in_tree():
		return -1.0
	var inv := global_transform.affine_inverse()
	var o := inv * from
	var d := inv.basis * dir
	if o.z <= 0.0 or d.z >= -0.001:
		return -1.0
	var t := -o.z / d.z
	var p := o + d * t
	if t > reach or absf(p.x) >= size.x / 2.0 or absf(p.y) >= size.y / 2.0:
		return -1.0
	spot = Vector2(p.x, p.y)
	return t
