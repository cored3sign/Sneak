class_name Models
extends RefCounted
## Small things that aren't part of the building's mesh: what's hidden in it, what comes
## out of the bag, and the pictures in the Grab menu. Each stands on its origin.

const PAPER := Color(0.92, 0.91, 0.86)
const TROPHIES := ["Rubber duck", "Snow globe", "Golden stapler", "Employee of the month"]
const NAMES := {
	"paper": "Paper", "wad": "Wad of paper", "mug": "Mug", "pen": "Pen", "stapler": "Stapler", "can": "Can",
	"note": "Note", "map": "Map", "key": "Master key", "slippers": "Slippers", "card": "Keycard",
}
const SIZES := {
	"paper": Vector3(0.2, 0.002, 0.28), "wad": Vector3(0.07, 0.065, 0.07), "mug": Vector3(0.085, 0.095, 0.085), "pen": Vector3(0.14, 0.01, 0.012),
	"stapler": Vector3(0.15, 0.055, 0.04), "can": Vector3(0.066, 0.12, 0.066), "note": Vector3(0.1, 0.003, 0.1), "map": Vector3(0.19, 0.003, 0.26),
	"trophy": Vector3(0.1, 0.12, 0.1), "key": Vector3(0.05, 0.012, 0.11), "slippers": Vector3(0.2, 0.07, 0.26), "card": Vector3(0.104, 0.003, 0.066),
}


static func title(item: Dictionary) -> String:
	match item.k:
		"trophy": return TROPHIES[int(item.get("look", 0))]
		"card": return "%s card" % String(item.color).capitalize()
		"note": return item.get("title", "Note")
		_: return NAMES.get(item.k, item.k)


## `level` is only needed for a map.
static func make(item: Dictionary, level: Level = null) -> Node3D:
	var at := Node3D.new()
	var dark := Color(0.08, 0.08, 0.09)
	match item.k:
		"paper": _sheet(at, Vector2(0.2, 0.28), PAPER)
		"wad": Shapes.put(at, Guard.stack([[0.0, 0.018, 0.02, 0], [0.018, 0.034, 0.031, 0], [0.042, 0.033, 0.035, 0], [0.064, 0.016, 0.014, 0]], 7, 3), Shapes.paint(PAPER, 0.03))
		"mug":
			var c := Shapes.paint(Color(0.24, 0.42, 0.52), 0.3)
			Shapes.tube(at, 0.036, 0.04, 0.095, 10, c, Vector3(0, 0.0475, 0))
			Shapes.boxes(at, [[Vector3(0.03, 0.012, 0.014), Vector3(0.05, 0.028, 0)], [Vector3(0.03, 0.012, 0.014), Vector3(0.05, 0.07, 0)], [Vector3(0.01, 0.05, 0.014), Vector3(0.062, 0.049, 0)]], c)
		"pen": Shapes.boxes(at, [[Vector3(0.1, 0.01, 0.01), Vector3(-0.02, 0.005, 0), Vector3.ZERO, Color(0.1, 0.2, 0.55)], [Vector3(0.035, 0.011, 0.011), Vector3(0.05, 0.005, 0), Vector3.ZERO, Color(0.9, 0.9, 0.88)]], Shapes.paint(Color.WHITE, 0.3))
		"stapler": _stapler(at, Color(0.62, 0.1, 0.08), 0.25)
		"can":
			Shapes.tube(at, 0.033, 0.033, 0.104, 10, Shapes.paint(Color(0.66, 0.12, 0.1), 0.35), Vector3(0, 0.058, 0))
			Shapes.tube(at, 0.028, 0.028, 0.12, 10, Shapes.paint(Color(0.7, 0.72, 0.73), 0.5), Vector3(0, 0.06, 0))
		"note":
			_sheet(at, Vector2(0.1, 0.1), Color(0.98, 0.86, 0.32))
			_write(at, "%s\n%s" % [item.get("title", ""), " ".join(String(item.get("text", "")).split(""))], 0.0185, Vector3(0, 0.0025, 0))
		"map":
			_sheet(at, Vector2(0.19, 0.26), Color(0.88, 0.85, 0.74))
			_plan(at, item, level)
		"key":
			var brass := Shapes.paint(Color(0.86, 0.68, 0.26), 0.6, 0.12)
			var ring := TorusMesh.new()
			ring.inner_radius = 0.013
			ring.outer_radius = 0.022
			ring.rings = 12
			ring.ring_segments = 5
			Shapes.put(at, ring, brass, Vector3(0, 0.006, 0.035))
			Shapes.boxes(at, [[Vector3(0.009, 0.009, 0.075), Vector3(0, 0.006, -0.022)], [Vector3(0.018, 0.007, 0.009), Vector3(0.011, 0.006, -0.052)], [Vector3(0.014, 0.007, 0.009), Vector3(0.009, 0.006, -0.036)]], brass)
		"slippers":
			var felt := Shapes.paint(Color(0.5, 0.17, 0.2), 0.02)
			var sole := Shapes.paint(Color(0.25, 0.2, 0.17), 0.02)
			for x: float in [-0.052, 0.052]:
				Shapes.block(at, Vector3(0.088, 0.014, 0.25), sole, Vector3(x, 0.007, 0))
				Shapes.put(at, Guard.stack([[0.012, 0.045, 0.074, 0], [0.034, 0.041, 0.068, -0.002], [0.05, 0.024, 0.046, 0.004]], 12, 4, true), felt, Vector3(x, 0, -0.055))
		"card":
			var color: Color = Puzzles.CARD_COLORS[item.color]
			Shapes.block(at, Vector3(0.104, 0.0025, 0.066), Shapes.paint(Color(0.93, 0.93, 0.9), 0.2, 0.15), Vector3(0, 0.0012, 0))
			Shapes.block(at, Vector3(0.104, 0.0008, 0.024), Shapes.paint(color, 0.2, 0.35), Vector3(0, 0.0027, -0.0205))
			_write(at, "Exit" if item.color == "exit" else String(item.color).capitalize(), 0.02, Vector3(0, 0.0032, 0.012))
		"trophy":
			match int(item.get("look", 0)):
				0:  # a duck
					var yellow := Shapes.paint(Color(0.98, 0.78, 0.1), 0.35)
					Shapes.put(at, Guard.stack([[0.0, 0.03, 0.04, 0], [0.025, 0.044, 0.056, 0], [0.05, 0.034, 0.045, 0.006], [0.058, 0.02, 0.028, 0.012]], 10, 9), yellow)
					Shapes.put(at, Guard.stack([[0.05, 0.018, 0.018, -0.028], [0.072, 0.028, 0.028, -0.03], [0.098, 0.018, 0.018, -0.028]], 9, 8), yellow)
					Shapes.boxes(at, [[Vector3(0.024, 0.007, 0.022), Vector3(0, 0.072, -0.064)]], Shapes.paint(Color(0.92, 0.38, 0.06), 0.3))
					Shapes.boxes(at, [[Vector3(0.006, 0.008, 0.006), Vector3(-0.015, 0.084, -0.052)], [Vector3(0.006, 0.008, 0.006), Vector3(0.015, 0.084, -0.052)]], Shapes.paint(dark, 0.5))
				1:  # a snow globe with an office tower
					Shapes.tube(at, 0.045, 0.038, 0.03, 10, Shapes.paint(Color(0.35, 0.2, 0.13), 0.2), Vector3(0, 0.015, 0))
					Shapes.boxes(at, [[Vector3(0.022, 0.05, 0.02), Vector3(0, 0.055, 0), Vector3.ZERO, Color(0.35, 0.42, 0.5)], [Vector3(0.018, 0.028, 0.018), Vector3(0.018, 0.044, 0.004), Vector3.ZERO, Color(0.6, 0.35, 0.28)]], Shapes.paint(Color.WHITE, 0.2))
					var ball := SphereMesh.new()
					ball.radius = 0.045
					ball.height = 0.09
					ball.radial_segments = 14
					ball.rings = 8
					var glass := StandardMaterial3D.new()
					glass.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
					glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
					glass.albedo_color = Color(0.75, 0.88, 1.0, 0.28)
					Shapes.put(at, ball, glass, Vector3(0, 0.07, 0))
				2: _stapler(at, Color(0.95, 0.74, 0.2), 0.8)
				_:  # a framed photo of somebody's cat
					Shapes.block(at, Vector3(0.1, 0.12, 0.012), Shapes.paint(Color(0.8, 0.62, 0.25), 0.5), Vector3(0, 0.06, 0), 0.003)
					Shapes.block(at, Vector3(0.076, 0.076, 0.002), Shapes.paint(Color(0.55, 0.68, 0.72), 0.05), Vector3(0, 0.068, 0.0065))
					var fur := Shapes.paint(Color(0.24, 0.22, 0.22), 0.05)
					Shapes.boxes(at, [[Vector3(0.036, 0.028, 0.001), Vector3(0, 0.062, 0.008)], [Vector3(0.05, 0.02, 0.001), Vector3(0, 0.041, 0.008)], [Vector3(0.011, 0.011, 0.001), Vector3(-0.011, 0.077, 0.008), Vector3(0, 0, PI / 4)], [Vector3(0.011, 0.011, 0.001), Vector3(0.011, 0.077, 0.008), Vector3(0, 0, PI / 4)]], fur)
					Shapes.boxes(at, [[Vector3(0.006, 0.006, 0.001), Vector3(-0.008, 0.065, 0.009)], [Vector3(0.006, 0.006, 0.001), Vector3(0.008, 0.065, 0.009)]], Shapes.paint(Color(0.7, 0.9, 0.3), 0.1, 0.7))
					Shapes.label(at, "Employee of\nthe month", Vector3(0, 0.017, 0.0068), 0.0085, dark)
	return at


static func _sheet(at: Node3D, size: Vector2, color: Color) -> void:
	Shapes.block(at, Vector3(size.x, 0.0014, size.y), Shapes.paint(color, 0.03), Vector3(0, 0.001, 0))


## Flat on its back, to be read from above, the top to the north.
static func _write(at: Node3D, text: String, height: float, where: Vector3) -> void:
	var l := Shapes.label(at, text, where, height, Color(0.06, 0.06, 0.1))
	l.rotation.x = -PI / 2.0
	l.outline_size = 0
	l.line_spacing = -8


static func _stapler(at: Node3D, color: Color, shine: float) -> void:
	Shapes.boxes(at, [[Vector3(0.15, 0.012, 0.036), Vector3(0, 0.006, 0)]], Shapes.paint(Color(0.12, 0.12, 0.13), 0.3))
	Shapes.boxes(at, [[Vector3(0.146, 0.022, 0.03), Vector3(0, 0.034, 0), Vector3(0, 0, 0.12)]], Shapes.paint(color, shine, 0.1 if shine > 0.5 else 0.0))


## The rooms, with a red cross in those where something is.
static func _plan(at: Node3D, item: Dictionary, level: Level) -> void:
	if level == null or level.size == Vector2.ZERO:
		return
	var ink := Color(0.16, 0.18, 0.24)
	var red := Color(0.85, 0.1, 0.06)
	var turned := level.size.x > level.size.y  # the long side goes along the sheet
	var long := maxf(level.size.x, level.size.y)
	var wide := minf(level.size.x, level.size.y)
	var k := minf(0.24 / long, 0.17 / wide)
	var spot := func(p: Vector2) -> Vector3:
		var q := (p - level.size / 2.0) * k
		return Vector3(-q.y, 0.0022, q.x) if turned else Vector3(q.x, 0.0022, q.y)
	var parts := []
	var line := func(a: Vector3, b: Vector3, w: float, c: Color) -> void:
		parts.append([Vector3(w, 0.0004, a.distance_to(b) + w), (a + b) / 2.0, Vector3(0, atan2(b.x - a.x, b.z - a.z), 0), c])
	for r: Dictionary in level.data.rooms:
		var c := [Vector2(r.r[0], r.r[1]), Vector2(r.r[0] + r.r[2], r.r[1]), Vector2(r.r[0] + r.r[2], r.r[1] + r.r[3]), Vector2(r.r[0], r.r[1] + r.r[3])]
		for i in 4:
			line.call(spot.call(c[i]), spot.call(c[(i + 1) % 4]), 0.0012, ink)
		var l := Shapes.label(at, r.id, spot.call(Vector2(r.r[0] + r.r[2] / 2.0, r.r[1] + r.r[3] / 2.0)) + Vector3(0, 0.0006, 0), 0.0105, ink)
		l.rotation = Vector3(-PI / 2.0, 0, 0)  # upright on the sheet
	for z: Dictionary in level.data.get("zones", []):
		if z.id in item.get("marks", []):
			var r: Array = z.rects[0]
			var m: Vector3 = spot.call(Vector2(r[0] + r[2] / 2.0, r[1] + r[3] / 2.0)) + Vector3(0, 0.0004, 0)
			for s: float in [-1.0, 1.0]:
				line.call(m + Vector3(-0.009, 0, -0.009 * s), m + Vector3(0.009, 0, 0.009 * s), 0.0024, red)
	Shapes.boxes(at, parts, Shapes.paint(Color.WHITE, 0.0))


## Lights a model by the room it's in.
static func light(node: Node3D, glow: Vector3) -> void:
	for part: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		if part.material_override is ShaderMaterial and part.material_override.shader == Shapes.FIGURE:
			part.material_override.set_shader_parameter("glow", glow)
