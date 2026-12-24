class_name Building
extends Node3D
## Makes the rooms from the level: one mesh with its light baked into vertex colors,
## so the whole floor is a single draw call. Room numbers hang over the doors.

const SHADES := {"w": 0.97, "g": 0.72, "k": 0.13}
const LIGHT := Vector3(0.36, 0.84, 0.41)
const TILE := 0.5

var level: Level
var _st := SurfaceTool.new()


func build(from: Level) -> void:
	level = from
	_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for b: Dictionary in level.data.boxes:
		_box(Level.to_box(b.b), SHADES[b.c])
	for p: Dictionary in level.data.prisms:
		_prism(p)
	_floor_and_ceiling()
	# The street outside the exit
	var out: Array = level.data.spots.exitDoor.at
	_quad(Vector3(out[0] - 5, 0, out[2]), Vector3(10, 0, 0), Vector3(0, 0, 8), Color.WHITE, Color.WHITE, Vector3.UP)
	_st.index()
	var node := MeshInstance3D.new()
	node.mesh = _st.commit()
	node.material_override = ShaderMaterial.new()
	node.material_override.shader = preload("res://shaders/building.gdshader")
	add_child(node)
	_numbers()


static func shade(n: Vector3, base: float) -> Color:
	var s := base * (0.74 + 0.26 * maxf(n.dot(LIGHT), 0.0) + 0.05 * n.x - 0.03 * n.z)
	return Color(s, s, s * 1.01 + 0.004)


func _corner(p: Vector3, c: Color) -> void:
	_st.set_color(c)
	_st.add_vertex(p)


## A flat piece from `at` along u and v. The first color is at the v = 0 end.
func _quad(at: Vector3, u: Vector3, v: Vector3, c0: Color, c1: Color, normal: Vector3) -> void:
	var p := [at, at + u, at + u + v, at + v]
	var c := [c0, c0, c1, c1]
	# Godot's front faces are clockwise.
	var order := [0, 2, 1, 0, 3, 2] if u.cross(v).dot(normal) > 0.0 else [0, 1, 2, 0, 2, 3]
	for i: int in order:
		_corner(p[i], c[i])


func _box(b: AABB, base: float) -> void:
	var s := b.size
	if b.end.y < level.height - 0.01:
		var top := shade(Vector3.UP, base)
		_quad(b.position + Vector3(0, s.y, 0), Vector3(s.x, 0, 0), Vector3(0, 0, s.z), top, top, Vector3.UP)
	if b.position.y > 0.01:
		var under := shade(Vector3.DOWN, base * 0.9)
		_quad(b.position, Vector3(s.x, 0, 0), Vector3(0, 0, s.z), under, under, Vector3.DOWN)
	for side: Array in [[Vector3.BACK, Vector3(0, 0, s.z), Vector3(s.x, 0, 0)], [Vector3.FORWARD, Vector3.ZERO, Vector3(s.x, 0, 0)], [Vector3.RIGHT, Vector3(s.x, 0, 0), Vector3(0, 0, s.z)], [Vector3.LEFT, Vector3.ZERO, Vector3(0, 0, s.z)]]:
		var c := shade(side[0], base)
		var from: Vector3 = b.position + side[1]
		var up := s.y
		if b.position.y < 0.01 and s.y > 0.4:  # darker where it meets the floor
			_quad(from, side[2], Vector3(0, 0.35, 0), c.darkened(0.16), c, side[0])
			from.y += 0.35
			up -= 0.35
		_quad(from, side[2], Vector3(0, up, 0), c, c, side[0])


func _prism(p: Dictionary) -> void:
	var at := Level.to_place(p.at)
	var n := int(p.n)
	var base: float = SHADES[p.c]
	var top := at + Vector3(0, p.h, 0)
	for i in n:
		var a := Vector3(cos(TAU * i / n + p.turn), 0, sin(TAU * i / n + p.turn))
		var b := Vector3(cos(TAU * (i + 1) / n + p.turn), 0, sin(TAU * (i + 1) / n + p.turn))
		var r0: float = p.r0
		var r1: float = p.r1
		var a0 := at + a * r0
		var b0 := at + b * r0
		var a1 := top + a * r1
		var b1 := top + b * r1
		var out := (b0 - a0 if r0 > r1 else b1 - a1).cross(a1 - a0).normalized()
		out = out if out.dot(a + b) > 0.0 else -out
		var c := shade(out, base)
		_tri(a0, b0, b1, c, out)
		_tri(a0, b1, a1, c, out)
		_tri(top, a1, b1, shade(Vector3.UP, base), Vector3.UP)


func _tri(a: Vector3, b: Vector3, c: Vector3, color: Color, normal: Vector3) -> void:
	var flip := (b - a).cross(c - a).dot(normal) > 0.0
	for p: Vector3 in ([a, c, b] if flip else [a, b, c]):
		_corner(p, color)


## Soft shadows gather where things stand on the floor.
func _floor_and_ceiling() -> void:
	var nx := int(level.size.x / TILE)
	var nz := int(level.size.y / TILE)
	var dark := PackedFloat32Array()
	dark.resize((nx + 1) * (nz + 1))
	for b: Dictionary in level.data.boxes:
		if b.b[1] > 0.8 or not b.get("solid", false):
			continue
		var r := Rect2(b.b[0], b.b[2], b.b[3] - b.b[0], b.b[5] - b.b[2])
		var g := r.grow(0.7)
		for i in range(maxi(0, ceili(g.position.x / TILE)), mini(nx, floori(g.end.x / TILE)) + 1):
			for j in range(maxi(0, ceili(g.position.y / TILE)), mini(nz, floori(g.end.y / TILE)) + 1):
				var p := Vector2(i, j) * TILE
				var d := p.distance_to(p.clamp(r.position, r.end))
				var k := j * (nx + 1) + i
				dark[k] = maxf(dark[k], 1.0 - d / 0.7)
	for i in nx:
		for j in nz:
			var p := Vector3(i, 0, j) * TILE
			var c := []
			for o: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				var k := dark[(j + o.y) * (nx + 1) + i + o.x]
				c.append(Color(0.93, 0.93, 0.94).darkened(0.2 * k))
			var q := [p, p + Vector3(TILE, 0, 0), p + Vector3(TILE, 0, TILE), p + Vector3(0, 0, TILE)]
			for o: int in [0, 1, 2, 0, 2, 3]:
				_corner(q[o], c[o])
			# The ceiling, with rows of lamps
			var lamp := i % 6 in [2, 3] and j % 5 == 2
			var shine := Color.WHITE if lamp else Color(0.82, 0.82, 0.83)
			_quad(p + Vector3(0, level.height, 0), Vector3(TILE, 0, 0), Vector3(0, 0, TILE), shine, shine, Vector3.DOWN)


## A number over each door, on the side it's read from.
func _numbers() -> void:
	for d: Dictionary in level.data.doors:
		var across := Vector3(0, 0, 1) if d.axis == "x" else Vector3(1, 0, 0)
		var at := Vector3(d.x, 2.42, d.z)
		for way: Vector3 in [across, -across]:
			var beyond := at - way * 0.4
			var id := level.room_at(Vector2(beyond.x, beyond.z))
			if id == "" or beyond.z < 0 or beyond.z > level.size.y:
				continue
			var plate := MeshInstance3D.new()
			var quad := QuadMesh.new()
			quad.size = Vector2(0.52, 0.27)
			var black := StandardMaterial3D.new()
			black.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			black.albedo_color = Color(0.05, 0.05, 0.05)
			quad.material = black
			plate.mesh = quad
			var label := Label3D.new()
			label.text = id
			label.font_size = 96
			label.pixel_size = 0.0022
			label.outline_size = 0
			label.position.z = 0.004
			plate.add_child(label)
			plate.transform = Transform3D(Basis(Vector3.UP, atan2(way.x, way.z)), at + way * 0.09)
			add_child(plate)
