class_name Veil
extends MeshInstance3D
## What closes in around the view: a narrower view while walking, for comfort, red when
## a guard is noticing the player, and all red when shot.

var _material := ShaderMaterial.new()
var _hole := 1.2
var _tint := Color(1, 1, 1, 0)
var _flood := 0.0  # 1 is all red


func _init() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 32:
		var a := Vector3(cos(TAU * i / 32.0), sin(TAU * i / 32.0), 0)
		var b := Vector3(cos(TAU * (i + 1) / 32.0), sin(TAU * (i + 1) / 32.0), 0)
		for p: Array in [[a, 0], [a, 1], [b, 1], [a, 0], [b, 1], [b, 0]]:
			st.set_uv(Vector2(p[1], 0))
			st.add_vertex(p[0])
	mesh = st.commit()
	custom_aabb = AABB(Vector3(-4, -4, -1), Vector3(8, 8, 2))
	_material.shader = preload("res://shaders/veil.gdshader")
	_material.render_priority = 100
	material_override = _material
	position.z = -0.6
	visible = false


func shot() -> void:
	_flood = 1.0


func update(delta: float, speed: float, danger: float, down: bool) -> void:
	_flood = 1.0 if down else move_toward(_flood, 0.0, delta * 1.4)
	var red := smoothstep(0.05, 1.0, danger)
	var narrow := clampf(speed / Walker.FAST, 0.0, 1.0)
	var hole := minf(lerpf(1.1, 0.5, narrow), lerpf(1.1, 0.32, red))
	var tint := Color(0.85, 0.85, 0.87, narrow * 0.9).lerp(Color(0.9, 0.04, 0.02, 0.85), red)
	_hole = lerpf(_hole, hole, minf(delta * 8.0, 1.0))
	_tint = _tint.lerp(tint, minf(delta * 8.0, 1.0))
	visible = _tint.a > 0.02 or _flood > 0.0
	_material.set_shader_parameter("hole", 0.0 if _flood > 0.0 else _hole)
	_material.set_shader_parameter("tint", Color(0.9, 0.04, 0.02, _flood) if _flood > 0.0 else _tint)
