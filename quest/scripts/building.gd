class_name Building
extends Node3D
## Shows the rooms: one mesh from the server with its light already in it, so the whole
## floor is a single draw call. Room numbers hang over the doors.

const LIGHT_CELL := 0.5  # see bake() in server/building/mesh.js

var level: Level

var _rooms := MeshInstance3D.new()
var _signs := Node3D.new()
var _glow := PackedColorArray()  # how bright it is, on a grid
var _across := 0


func _init() -> void:
	var material := ShaderMaterial.new()
	material.shader = preload("res://shaders/building.gdshader")
	_rooms.material_override = material
	add_child(_rooms)
	add_child(_signs)


## A mesh from what the server's pack() wrote, or null if it can't be used.
static func to_mesh(made: Variant) -> ArrayMesh:
	if not (made is Array and made.size() == 5 and made[0] is PackedVector3Array and made[1] is PackedColorArray and made[2] is PackedInt32Array):
		return null
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = made[0]
	arrays[Mesh.ARRAY_COLOR] = made[1]
	arrays[Mesh.ARRAY_INDEX] = made[2]
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func build(from: Level, made: Array) -> bool:
	level = from
	var mesh := to_mesh(made)
	if mesh == null:
		return false
	_rooms.mesh = mesh
	_glow = made[3]
	_across = made[4]
	for old in _signs.get_children():
		old.queue_free()
	_number_doors()
	return true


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
	var c := _glow[i].lerp(_glow[i + 1], fposmod(x, 1.0)).lerp(_glow[i + _across].lerp(_glow[i + _across + 1], fposmod(x, 1.0)), fposmod(z, 1.0))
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
