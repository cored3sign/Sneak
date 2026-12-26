class_name Stairwell
extends Node3D
## Shows a stairwell: the server's mesh, floor numbers, and the door on the other floor,
## which is always shut.

var _walls := MeshInstance3D.new()
var _extra := Node3D.new()


func setup(mesh: Mesh) -> Stairwell:
	_walls.mesh = mesh
	var material := ShaderMaterial.new()
	material.shader = preload("res://shaders/building.gdshader")
	material.set_shader_parameter("grain", preload("res://textures/grain.png"))
	var hard := PackedFloat32Array()
	hard.resize(Building.ZONES)
	hard.fill(1.0)
	material.set_shader_parameter("hard", hard)  # concrete, and no lamps to shine in it
	_walls.material_override = material
	add_child(_walls)
	add_child(_extra)
	return self


## `number` is the floor in view.
func place(stairs: Stairs, number: int) -> void:
	position = Vector3(stairs.at.x, stairs.top, stairs.at.y)
	rotation.y = PI if stairs.way < 0.0 else 0.0
	for old in _extra.get_children():
		old.queue_free()
	var upper := number if stairs.door == "exit" else number + 1
	for i in 2:
		var y := -Stairs.RISE * i
		Shapes.label(_extra, str(upper - i), Vector3(0.92, y + 1.55, 0.098), 0.5, Color(0.2, 0.24, 0.27))
		Shapes.label(_extra, "Floor", Vector3(0.92, y + 1.92, 0.098), 0.13, Color(0.2, 0.24, 0.27))
		if upper - i != number:
			var steel := Shapes.paint(Puzzles.EXIT_STEEL if i == 0 else Puzzles.STEEL, 0.1)
			steel.set_shader_parameter("glow", Vector3.ONE * 0.6)
			Shapes.block(_extra, Vector3(Stairs.DOOR, 2.1, 0.05), steel, Vector3(0, y + 1.05, 0))
	var sign := Node3D.new()
	sign.position = Vector3(-0.7, 1.13 - Stairs.RISE, 1.335)
	sign.rotation = Vector3(0, PI, 0.06)
	_extra.add_child(sign)
	var red := Shapes.paint(Color(0.72, 0.1, 0.07), 0.1, 0.35)
	Shapes.block(sign, Vector3(0.66, 0.2, 0.012), red)
	Shapes.label(sign, "Stairs blocked", Vector3(0, 0, 0.009), 0.085, Color.WHITE)
