class_name Building
extends Node3D
## Shows the rooms: one mesh from the server with its light already in it, so the whole
## floor is a single draw call. Room numbers hang over the doors.

const ZONES := 32  # as in the shader
const SHINE_CELL := 0.15  # metres, in the picture of the lamps that shine in hard floors
const LIGHT_CELL := 0.5  # see bake() in server/building/mesh.js

var level: Level

var _rooms := MeshInstance3D.new()
var _signs := Node3D.new()
var _glow := PackedColorArray()  # how bright it is, on a grid
var _across := 0
var _lit := PackedColorArray()  # the same, with some lamps off
var _off := PackedFloat32Array()  # of each zone: 1 when its lamps are off, see lights.gd
var _things := []  # the mesh of all that can be moved, for things.gd


func _init() -> void:
	var material := ShaderMaterial.new()
	material.shader = preload("res://shaders/building.gdshader")
	material.set_shader_parameter("grain", preload("res://textures/grain.png"))
	_rooms.material_override = material
	add_child(_rooms)
	add_child(_signs)


## A mesh from what the server's pack() wrote, or null if it can't be used.
static func to_mesh(made: Variant, marks := PackedVector2Array()) -> ArrayMesh:
	if not (made is Array and made.size() in [3, 5] and made[0] is PackedVector3Array and made[1] is PackedColorArray and made[2] is PackedInt32Array):
		return null
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = made[0]
	arrays[Mesh.ARRAY_COLOR] = made[1]
	arrays[Mesh.ARRAY_INDEX] = made[2]
	if not marks.is_empty():
		arrays[Mesh.ARRAY_TEX_UV] = marks
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func build(from: Level, made: Array) -> bool:
	level = from
	var list: Array = level.data.get("things", [])
	var whole := made
	if made is Array and made.size() == 5 and made[0] is PackedVector3Array and not list.is_empty():
		# The corners of things come last, each around its own middle.
		var v := int(list[0].v[0])
		var i := int(list[0].i[0]) * 3  # they're counted in triangles
		whole = [made[0].slice(0, v), made[1].slice(0, v), made[2].slice(0, i), made[3], made[4]]
		_things = [made[0].slice(v), made[1].slice(v), made[2].slice(i)]
	var mesh := to_mesh(whole, _zones_of(whole[0].size()) if whole[0] is PackedVector3Array else PackedVector2Array())
	if mesh == null:
		return false
	_rooms.mesh = mesh
	_glow = made[3]
	_across = made[4]
	_lit = _glow
	_off.resize(ZONES)
	_show_off()
	_shine()
	for old in _signs.get_children():
		old.queue_free()
	_number_doors()
	return true


## Pictures of the ceiling for the shader: where lamps are lit, and whose room is below.
func _shine() -> void:
	var zones: Array = level.data.get("zones", [])
	var size := Vector2i((level.size / SHINE_CELL).ceil()).max(Vector2i.ONE)
	var lamps := Image.create(size.x, size.y, false, Image.FORMAT_L8)
	var owners := Image.create(size.x, size.y, false, Image.FORMAT_L8)
	var hard := PackedFloat32Array()
	hard.resize(ZONES)
	for z in zones.size():
		hard[z] = 1.0 if zones[z].get("hard", false) else 0.0
		for r: Array in zones[z].rects:
			owners.fill_rect(_cells(r), Color8(z + 1, z + 1, z + 1))
		for r: Array in zones[z].get("panes", []):
			lamps.fill_rect(_cells(r), Color.WHITE)
	lamps.resize(ceili(size.x / 2.0), ceili(size.y / 2.0), Image.INTERPOLATE_TRILINEAR)
	var m := _rooms.material_override as ShaderMaterial
	m.set_shader_parameter("lamps", ImageTexture.create_from_image(lamps))
	m.set_shader_parameter("owners", ImageTexture.create_from_image(owners))
	m.set_shader_parameter("hard", hard)
	m.set_shader_parameter("size", level.size)
	m.set_shader_parameter("high", float(level.data.get("height", 2.8)))


static func _cells(r: Array) -> Rect2i:
	var from := Vector2i((Vector2(r[0], r[1]) / SHINE_CELL).round())
	return Rect2i(from, Vector2i((Vector2(r[0] + r[2], r[1] + r[3]) / SHINE_CELL).round()) - from)


## For each corner, whose lamps light it: the number of a zone, or -1.
func _zones_of(count: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	var part := PackedVector2Array()
	var zones: Array = level.data.get("zones", [])
	for z in zones.size():
		var from := int(zones[z].v[0])
		if zones[z].v[1] <= zones[z].v[0]:
			continue
		part.resize(from - out.size())
		part.fill(Vector2(-1, 0))
		out.append_array(part)
		part.resize(int(zones[z].v[1]) - from)
		part.fill(Vector2(z, 0))
		out.append_array(part)
	part.resize(count - out.size())
	part.fill(Vector2(-1, 0))
	out.append_array(part)
	return out


func zone_at(p: Vector2) -> int:
	var zones: Array = level.data.get("zones", [])
	for z in zones.size():
		for r: Array in zones[z].rects:
			if Rect2(r[0], r[1], r[2], r[3]).has_point(p):
				return z
	return -1


## Turns the lamps of a zone down: 0 is on, 1 is off.
func dim(z: int, off: float) -> void:
	_off[z] = off
	_show_off()
	if _across == 0:
		return
	for r: Array in level.data.zones[z].rects:
		for i in range(ceili(r[0] / LIGHT_CELL), mini(int((r[0] + r[2]) / LIGHT_CELL), _across - 1) + 1):
			for j in range(ceili(r[1] / LIGHT_CELL), mini(int((r[1] + r[3]) / LIGHT_CELL), _glow.size() / _across - 1) + 1):
				var c := _glow[j * _across + i]
				var k := 1.0 - c.a * off
				_lit[j * _across + i] = Color(c.r * k, c.g * k, c.b * k, c.a)


## A lamp that flickers. Only looks; nobody can see any worse.
func flicker(z: int, off: float) -> void:
	var kept := _off[z]
	_off[z] = maxf(kept, off)
	_show_off()
	_off[z] = kept


func is_dark(z: int) -> bool:
	return z >= 0 and _off[z] > 0.5


func _show_off() -> void:
	(_rooms.material_override as ShaderMaterial).set_shader_parameter("off", _off)


## The light at a place, about as high as a person's chest.
func light_at(at: Vector3) -> Vector3:
	if _across == 0:
		return Vector3.ONE * 0.7
	if not level.stairs.is_empty() and (at.z < -0.1 or at.z > level.size.y + 0.1):
		return Vector3.ONE * 0.6  # on the stairs
	var down := _glow.size() / _across
	var x := clampf(at.x / LIGHT_CELL, 0.0, _across - 1.001)
	var z := clampf(at.z / LIGHT_CELL, 0.0, down - 1.001)
	var i := int(z) * _across + int(x)
	var c := _lit[i].lerp(_lit[i + 1], fposmod(x, 1.0)).lerp(_lit[i + _across].lerp(_lit[i + _across + 1], fposmod(x, 1.0)), fposmod(z, 1.0))
	return Vector3(c.r, c.g, c.b) * 0.9 + Vector3.ONE * 0.08


func _number_doors() -> void:
	for d: Dictionary in level.data.doors:
		var across := Vector3(0, 0, 1) if d.axis == "x" else Vector3(1, 0, 0)
		var at := Vector3(d.x, 2.36, d.z)
		for way: Vector3 in [across, -across]:
			var beyond := at - way * 0.4
			var id := level.room_at(Vector2(beyond.x, beyond.z))
			var out: bool = d.get("id", "") == "exit"
			if out == (id != ""):
				continue
			if out and level.room_at(Vector2(at.x + way.x * 0.4, at.z + way.z * 0.4)) == "":
				continue
			var plate := Node3D.new()
			var green := Color(0.10, 0.62, 0.32)
			Shapes.block(plate, Vector3(0.56 if out else 0.42, 0.24, 0.03), Shapes.paint(green if out else Color(0.13, 0.16, 0.2), 0.1, 1.0 if out else 0.0), Vector3.ZERO, 0.006)
			var label := Shapes.label(plate, "EXIT" if out else id, Vector3(0, 0, 0.017), 0.19, Color.WHITE)
			label.visibility_range_end = 14.0
			plate.transform = Transform3D(Basis(Vector3.UP, atan2(way.x, way.z)), at + way * 0.1)
			_signs.add_child(plate)
