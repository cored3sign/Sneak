class_name Puzzles
extends Node3D
## Everything in the building that can be used: the fuse panel, the keypad and its signs,
## the keycard, the exit alarm, the card reader, and the two doors. Black things are for
## using. It says what was done with `done` and leaves the rest to main.gd.

signal done(step: String)
signal said(text: String)  # something to tell the player
signal siren(at: Vector3)  # a wrong wire
signal sounded(which: String)

const REACH := 2.0
const BLACK := Color(0.04, 0.04, 0.04)
const WIRE_COLORS := {
	"red": Color(0.85, 0.07, 0.05), "yellow": Color(0.98, 0.78, 0.05), "blue": Color(0.05, 0.25, 0.8),
	"green": Color(0.05, 0.55, 0.2), "white": Color(1, 1, 1), "black": Color(0.03, 0.03, 0.03),
}

var level: Level
var steps: Array[String] = []  # done so far
var typed := ""

var _mission := {}
var _dealt: Node3D  # everything that belongs to this mission
var _on: Array = []  # the breakers
var _breakers: Array[RayButton] = []
var _levers: Array[MeshInstance3D] = []
var _screen: Label3D
var _keys := {}
var _card: RayButton
var _wires := {}  # color -> { button, stubs }
var _cut: Array = []
var _lamp: StandardMaterial3D
var _buttons := {}  # by name, for tests
var _slabs := {}  # door -> node
var _slide := {}  # door -> 0 shut to 1 open


func setup(from: Level) -> void:
	level = from
	for which: String in ["cellDoor", "exitDoor"]:
		var spot: Dictionary = level.data.spots[which]
		var slab := _solid(self, Vector3(spot.w, level.data.doorHeight, 0.07), Color(0.62, 0.62, 0.64))
		for x: float in [-0.3, 0.3]:
			var bar := _solid(slab, Vector3(spot.w - 0.2, 0.08, 0.09), BLACK)
			bar.position.y = x * 2.2
		_slabs[which] = slab
		_slide[which] = 0.0
		_place_door(which)
		level.set_door(which, true)


## Sets the building up for a mission, with some steps done already.
func deal(mission: Dictionary, already: Array) -> void:
	_mission = mission
	steps.clear()
	typed = ""
	if _dealt:
		_dealt.queue_free()
	_dealt = Node3D.new()
	add_child(_dealt)
	_buttons.clear()
	_build_panel()
	_build_keypad()
	_build_signs()
	_build_card()
	_build_alarm()
	_build_reader()
	for s: String in already:
		steps.append(s)
	for which: String in ["cellDoor", "exitDoor"]:
		var open := ("door" if which == "cellDoor" else "opened") in steps
		level.set_door(which, not open)
		_slide[which] = 1.0 if open else 0.0
		_place_door(which)
	if "power" in steps:
		_on = _mission.panel.want.duplicate()
		_show_breakers()
	if "card" in steps:
		_card.visible = false
	if "alarm" in steps:
		for w: String in _mission.alarm.order:
			_snip(w)
		_lamp.albedo_color = BLACK
	_show_keypad()


func button(which: String) -> RayButton:
	return _buttons.get(which)


func _process(delta: float) -> void:
	for which: String in _slabs:
		var open := ("door" if which == "cellDoor" else "opened") in steps
		if open and _slide[which] < 1.0:
			_slide[which] = minf(_slide[which] + delta * 0.9, 1.0)
			_place_door(which)


func _place_door(which: String) -> void:
	var spot: Dictionary = level.data.spots[which]
	_slabs[which].position = Level.to_place(spot.at) + Vector3(smoothstep(0.0, 1.0, _slide[which]) * (spot.w - 0.04), level.data.doorHeight / 2.0, 0.0)


func _finish(step: String) -> void:
	steps.append(step)
	done.emit(step)


# ------------------------------------------------------------------ building blocks

func _spot(which: Dictionary) -> Node3D:
	var node := Node3D.new()
	node.position = Level.to_place(which.at)
	node.rotation_degrees.y = which.turn
	_dealt.add_child(node)
	return node


static func _solid(parent: Node3D, size: Vector3, color: Color) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	box.material = material
	node.mesh = box
	parent.add_child(node)
	return node


static func _label(parent: Node3D, text: String, at: Vector3, height: float, color := BLACK) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.font_size = 64
	label.pixel_size = height / 64.0
	label.outline_size = 0
	label.modulate = color
	label.position = at
	parent.add_child(label)
	return label


func _use(parent: Node3D, which: String, text: String, at: Vector3, size: Vector2, on_press: Callable) -> RayButton:
	var b := RayButton.new().setup(text, which, size.x, false, size.y)
	b.reach = REACH
	b.position = at
	b.pressed.connect(func(_value: String) -> void: on_press.call())
	parent.add_child(b)
	_buttons[which] = b
	return b


# ------------------------------------------------------------------ the fuse panel

func _build_panel() -> void:
	var at := _spot(level.data.spots.panel)
	_solid(at, Vector3(0.62, 0.66, 0.05), Color(0.62, 0.62, 0.64))
	_label(at, "Fuse panel  %s" % _mission.panel.tag, Vector3(0, 0.27, 0.027), 0.055)
	_breakers.clear()
	_levers.clear()
	_on = _mission.panel.start.duplicate()
	for i in _on.size():
		var x := (i - 2.5) * 0.095
		_label(at, str(i + 1), Vector3(x, 0.19, 0.027), 0.045)
		var b := _use(at, "breaker%d" % i, "", Vector3(x, 0.05, 0.03), Vector2(0.08, 0.2), _flip.bind(i))
		_breakers.append(b)
		_levers.append(_solid(b, Vector3(0.05, 0.055, 0.03), BLACK))
	_use(at, "switch", "Main switch", Vector3(0, -0.2, 0.03), Vector2(0.4, 0.1), _throw).text_size(60).set_strong(true)
	_show_breakers()


func _flip(i: int) -> void:
	if "power" in steps:
		return
	_on[i] = not _on[i]
	sounded.emit("switch")
	_show_breakers()


## A lever that's up is on. The numbers and the light ground say the same.
func _show_breakers() -> void:
	for i in _on.size():
		_levers[i].position = Vector3(0, 0.055 if _on[i] else -0.055, 0.015)
		_breakers[i].paint(Color(0.93, 0.93, 0.93) if _on[i] else Color(0.4, 0.4, 0.42), BLACK)


func _throw() -> void:
	if "power" in steps:
		return
	if _on == _mission.panel.want:
		sounded.emit("power")
		_finish("power")
		_show_keypad()
	else:
		sounded.emit("wrong")
		said.emit("The fuses blew. Which breakers feed the keypad?")
		_on = _mission.panel.start.duplicate()
		_show_breakers()


# ------------------------------------------------------------------ the keypad and the signs

func _build_keypad() -> void:
	var at := _spot(level.data.spots.keypad)
	_solid(at, Vector3(0.32, 0.5, 0.05), Color(0.62, 0.62, 0.64))
	_solid(at, Vector3(0.27, 0.085, 0.056), BLACK).position.y = 0.185
	_screen = _label(at, "", Vector3(0, 0.185, 0.03), 0.055, Color.WHITE)
	_keys.clear()
	var keys := ["1", "2", "3", "4", "5", "6", "7", "8", "9", "Del", "0"]
	for i in keys.size():
		var k: String = keys[i]
		_keys[k] = _use(at, "key" + k, k, Vector3((i % 3 - 1) * 0.092, 0.09 - (i / 3) * 0.088, 0.03), Vector2(0.082, 0.078), _type.bind(k)).text_size(78)


func _type(k: String) -> void:
	if "door" in steps:
		return
	if not "power" in steps:
		sounded.emit("wrong")
		said.emit("The keypad is dead. It needs power.")
		return
	typed = typed.left(-1) if k == "Del" else (typed + k).left(4)
	sounded.emit("tap")
	if typed.length() == 4:
		if typed == _mission.code:
			sounded.emit("door")
			_finish("door")
			level.set_door("cellDoor", false)
		else:
			typed = ""
			sounded.emit("wrong")
			said.emit("Wrong code")
	_show_keypad()


func _show_keypad() -> void:
	_screen.text = "Open" if "door" in steps else " ".join(typed.rpad(4, "–").split("")) if "power" in steps else ""
	for k: String in _keys:
		_keys[k].paint(Color(0.95, 0.95, 0.95) if "power" in steps else Color(0.42, 0.42, 0.44), BLACK)


func _build_signs() -> void:
	for i in _mission.signs.size():
		var at := _spot(level.data.spots.signs[i])
		_solid(at, Vector3(0.44, 0.54, 0.015), Color(1, 1, 1))
		var edge := _solid(at, Vector3(0.47, 0.57, 0.01), BLACK)
		edge.position.z = -0.005
		_label(at, str(i + 1), Vector3(-0.17, 0.2, 0.01), 0.09)
		var node := MeshInstance3D.new()
		node.mesh = symbol(level.data.symbols[int(_mission.signs[i])], 0.15)
		node.position = Vector3(0, -0.03, 0.01)
		at.add_child(node)


## A flat shape from the polygons in level.json.
static func symbol(polygons: Array, scale_by: float) -> ArrayMesh:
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
	material.albedo_color = BLACK
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	st.set_material(material)
	return st.commit()


# ------------------------------------------------------------------ the keycard

func _build_card() -> void:
	var node := Node3D.new()
	node.position = Level.to_place(level.data.spots.cards[_mission.card]) + Vector3(0, 0.012, 0)
	# Lies on the desk, to be read from the chair's side.
	node.rotation_degrees = Vector3(-90, 180 if _mission.card != "108" else 0, 0)
	_dealt.add_child(node)
	_card = _use(node, "card", "Keycard", Vector3.ZERO, Vector2(0.19, 0.12), _take_card)
	_card.text_size(110)
	_card.set_strong(true)


func _take_card() -> void:
	_card.visible = false
	sounded.emit("card")
	_finish("card")


# ------------------------------------------------------------------ the exit alarm

func _build_alarm() -> void:
	var at := _spot(level.data.spots.alarm)
	_solid(at, Vector3(0.62, 0.6, 0.05), Color(0.62, 0.62, 0.64))
	_label(at, "Exit alarm  %s" % _mission.alarm.model, Vector3(-0.04, 0.24, 0.027), 0.055)
	var lamp := _solid(at, Vector3(0.045, 0.045, 0.06), Color(0.95, 0.05, 0.03))
	lamp.position = Vector3(0.26, 0.24, 0)
	_lamp = lamp.mesh.material
	_wires.clear()
	_cut = []
	var wires: Array = _mission.alarm.wires
	for i in wires.size():
		var x := (i - (wires.size() - 1) / 2.0) * 0.112
		var b := _use(at, "wire" + wires[i], "", Vector3(x, 0.03, 0.032), Vector2(0.032, 0.28), _cut_wire.bind(wires[i]))
		b.paint(WIRE_COLORS[wires[i]], BLACK)
		var stubs := Node3D.new()
		stubs.visible = false
		at.add_child(stubs)
		for y: float in [0.13, -0.075]:
			var stub := _solid(stubs, Vector3(0.032, 0.075, 0.006), WIRE_COLORS[wires[i]])
			stub.position = Vector3(x, y, 0.03)
			stub.rotation.z = 0.25 if y > 0 else -0.3
		_label(at, wires[i].capitalize(), Vector3(x, -0.17, 0.027), 0.038)
		_wires[wires[i]] = {"button": b, "stubs": stubs}
	_label(at, "Cut in order", Vector3(0, -0.245, 0.027), 0.04)


func _snip(color: String) -> void:
	_wires[color].button.visible = false
	_wires[color].stubs.visible = true


func _cut_wire(color: String) -> void:
	if "alarm" in steps:
		return
	var order: Array = _mission.alarm.order
	if order[_cut.size()] == color:
		_cut.append(color)
		_snip(color)
		sounded.emit("snip")
		if _cut == order:
			_lamp.albedo_color = BLACK
			_finish("alarm")
	else:
		_cut = []
		for w: String in _wires:  # it has spare wires
			_wires[w].button.visible = true
			_wires[w].stubs.visible = false
		said.emit("Wrong wire! They heard that. Hide!")
		siren.emit(Level.to_place(level.data.spots.alarm.at))


# ------------------------------------------------------------------ the way out

func _build_reader() -> void:
	var at := _spot(level.data.spots.reader)
	_solid(at, Vector3(0.22, 0.32, 0.05), Color(0.62, 0.62, 0.64))
	_label(at, "Exit", Vector3(0, 0.115, 0.027), 0.055)
	_use(at, "reader", "Swipe\ncard", Vector3(0, -0.03, 0.03), Vector2(0.17, 0.2), _swipe).text_size(70).set_strong(true)


func _swipe() -> void:
	if "opened" in steps:
		return
	if not "card" in steps:
		sounded.emit("wrong")
		said.emit("Locked. You need the keycard.")
	elif not "alarm" in steps:
		sounded.emit("wrong")
		said.emit("The exit alarm is still on. Turn it off in the server room.")
	else:
		sounded.emit("door")
		steps.append("opened")
		level.set_door("exitDoor", false)
		said.emit("It’s open. Run!")
