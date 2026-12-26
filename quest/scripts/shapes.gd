class_name Shapes
extends RefCounted
## Small building blocks for things made in code.

const FIGURE := preload("res://shaders/figure.gdshader")


## A material for guards and things to use: flat facets, lit by the room.
static func paint(color: Color, shine := 0.15, alight := 0.0) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = FIGURE
	m.set_shader_parameter("tint", color)
	m.set_shader_parameter("shine", shine)
	m.set_shader_parameter("alight", alight)
	return m


static func put(parent: Node3D, mesh: Mesh, material: Material, at := Vector3.ZERO) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.position = at
	parent.add_child(node)
	return node


## A box with its front edges cut off, so that they catch the light.
static func block(parent: Node3D, size: Vector3, material: Material, at := Vector3.ZERO, cut := 0.0) -> MeshInstance3D:
	if cut <= 0.0:
		var box := BoxMesh.new()
		box.size = size
		return put(parent, box, material, at)
	var h := size / 2.0
	var c := minf(cut, minf(h.x, h.y) * 0.9)
	var back := [Vector3(-h.x, -h.y, -h.z), Vector3(h.x, -h.y, -h.z), Vector3(h.x, h.y, -h.z), Vector3(-h.x, h.y, -h.z)]
	var edge := [Vector3(-h.x, -h.y, h.z - c), Vector3(h.x, -h.y, h.z - c), Vector3(h.x, h.y, h.z - c), Vector3(-h.x, h.y, h.z - c)]
	var front := [Vector3(-h.x + c, -h.y + c, h.z), Vector3(h.x - c, -h.y + c, h.z), Vector3(h.x - c, h.y - c, h.z), Vector3(-h.x + c, h.y - c, h.z)]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ring: Array in [[back, edge], [edge, front]]:
		for i in 4:
			var j := (i + 1) % 4
			for p: Vector3 in [ring[0][i], ring[1][j], ring[0][j], ring[0][i], ring[1][i], ring[1][j]]:
				st.add_vertex(p)
	for p: Vector3 in [front[0], front[2], front[1], front[0], front[3], front[2]]:
		st.add_vertex(p)
	return put(parent, st.commit(), material, at)


## Many boxes as one mesh, which is quicker to draw: [[size, at, turn?, color?], ...]
static func boxes(parent: Node3D, list: Array, material: Material) -> MeshInstance3D:
	return put(parent, boxes_mesh(list), material)


static func boxes_mesh(list: Array) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for b: Array in list:
		var turn := Basis.from_euler(b[2]) if b.size() > 2 else Basis()
		var h: Vector3 = b[0] / 2.0
		if b.size() > 3:
			st.set_color(b[3])
		for axis in 3:
			for way: float in [-1.0, 1.0]:
				var n := Vector3.ZERO
				n[axis] = way
				var u := Vector3.ZERO
				u[(axis + 1) % 3] = 1.0
				var v := n.cross(u)
				var c := []
				for k: Array in [[-1, -1], [1, -1], [1, 1], [-1, 1]]:
					c.append(turn * ((n + u * k[0] + v * k[1]) * h) + b[1])
				for i in [0, 2, 1, 0, 3, 2]:
					st.add_vertex(c[i])
	return st.commit()


static func tube(parent: Node3D, r0: float, r1: float, length: float, sides: int, material: Material, at := Vector3.ZERO) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.bottom_radius = r0
	mesh.top_radius = r1
	mesh.height = length
	mesh.radial_segments = sides
	mesh.rings = 1
	return put(parent, mesh, material, at)


static func label(parent: Node3D, text: String, at: Vector3, height: float, color := Color(0.05, 0.05, 0.05)) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font_size = 64
	l.pixel_size = height / 64.0
	l.outline_size = 0
	l.modulate = color
	l.position = at
	parent.add_child(l)
	return l


## A flat shape from polygons, each a list of [x, y] with y down.
static func symbol(polygons: Array, scale_by: float, color: Color) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for polygon: Array in polygons:
		var flat := PackedVector2Array()
		for p: Array in polygon:
			flat.append(Vector2(p[0], -p[1]) * scale_by)
		for i in Geometry2D.triangulate_polygon(flat):
			st.add_vertex(Vector3(flat[i].x, flat[i].y, 0))
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	var node := MeshInstance3D.new()
	node.mesh = st.commit()
	node.material_override = material
	return node
