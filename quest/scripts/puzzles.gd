class_name Puzzles
extends Node3D
## Everything in the building that can be used, made from the mission's gadgets: fuse
## panels, keypads, signs, keycards, card readers, the exit alarm, and the locked doors.
## Fingers do the work: flip breakers and press keys with a fingertip, pinch and tear out
## wires, take hold of the main switch, carry a keycard to its reader. Pointing from up
## to two metres and pulling the trigger works too.
## It says what was done with `done` and leaves the rest to main.gd.

signal done(step: String)
signal said(text: String)  # something to tell the player
signal siren(at: Vector3)  # a wrong wire
signal sounded(which: String)
signal moved_door(at: Vector3)  # loud enough to be heard near by
signal heard_door(which: String, at: Vector3)  # fell shut, or a guard opens it

const REACH := 2.0
const NEAR := 9.0  # metres; things further away aren't drawn
const INK := Color(0.05, 0.05, 0.06)
const METAL := Color(0.46, 0.49, 0.5)
const DARK := Color(0.12, 0.13, 0.15)
const RED := Color(0.9, 0.1, 0.05)
const GREEN := Color(0.15, 0.85, 0.35)
const WIRE_COLORS := {
	"red": Color(0.82, 0.09, 0.06), "yellow": Color(0.93, 0.74, 0.08), "blue": Color(0.09, 0.3, 0.8),
	"green": Color(0.08, 0.52, 0.22), "white": Color(0.92, 0.92, 0.9), "black": Color(0.05, 0.05, 0.05),
}
const CARD_COLORS := {
	"blue": Color(0.12, 0.33, 0.78), "green": Color(0.1, 0.5, 0.25), "yellow": Color(0.92, 0.72, 0.1),
	"purple": Color(0.45, 0.2, 0.62), "exit": Color(0.78, 0.1, 0.07),
}
const WOOD := Color(0.42, 0.33, 0.24)
const STEEL := Color(0.29, 0.36, 0.42)
const EXIT_STEEL := Color(0.45, 0.14, 0.11)
const LEVER_UP := 0.75  # radians, off
const LEVER_DOWN := 2.45  # on

var level: Level
var building: Building
var hands: Array[Hand] = []
var steps: Array[String] = []  # done so far

var _mission := {}
var _gadgets: Array[Dictionary] = []  # { type, node, and what its kind needs }
var _doors := {}  # id -> { hinge, goal: where it swings to or -1, handle, lamps, room }; see also level.gd
var _cards := {}  # color -> { grip, home }
var _opened := {}  # door id -> true, once it isn't locked
var _buttons := {}  # by name, for tests
var _grips := {}
var _look_t := 0.0


## Sets the building up for a mission, with some steps done already.
func deal(mission: Dictionary, from: Level, rooms: Building, already: Array) -> void:
	level = from
	building = rooms
	_mission = mission
	clear()
	for d: Dictionary in level.data.doors:
		if d.has("id"):
			if not Level.is_plain(d.id):
				level.set_door(d.id, true)
			_build_door(d)
			_swing_door(d.id, level.hinges(d.id).angle)
			if d.id == "entry":
				level.unlock(d.id)
	for g: Dictionary in mission.gadgets:
		var node := Node3D.new()
		node.position = Level.to_place(g.at)
		node.rotation_degrees.y = g.turn
		add_child(node)
		var made := {"type": g.type, "node": node, "about": g}
		_gadgets.append(made)
		match g.type:
			"panel": _build_panel(made)
			"keypad": _build_keypad(made)
			"sign": _build_sign(made)
			"card": _build_card(made)
			"reader": _build_reader(made)
			"alarm": _build_alarm(made)
			"lamp": _build_lamp(made)
		_light(node, node.global_position + node.global_basis.z * 0.4)
	for s: String in already:
		steps.append(s)
	for g in _gadgets:
		var step: String = g.about.get("step", "")
		if step in steps:
			_restore(g, step)
	_show_all()


## Lamps went on or off.
func relight() -> void:
	for g in _gadgets:
		_light(g.node, g.node.global_position + g.node.global_basis.z * 0.4)
	for id: String in _doors:
		var d := level.door(id)
		_light(_doors[id].hinge, Vector3(d.x, 1.2, d.z - level.hinges(id).into * 0.6))


func clear() -> void:
	steps.clear()
	for hand in hands:
		if hand.holding:
			hand.holding.drop()
	for c: Dictionary in _cards.values():
		c.grip.queue_free()
	for g in _gadgets:
		g.node.queue_free()
	for d: Dictionary in _doors.values():
		d.hinge.queue_free()
	_gadgets.clear()
	_doors.clear()
	_cards.clear()
	_opened.clear()
	_buttons.clear()
	_grips.clear()


func _restore(g: Dictionary, step: String) -> void:
	match g.type:
		"panel":
			g.on = g.about.want.duplicate()
			g.lever.rotation.x = LEVER_DOWN
		"alarm":
			for w: String in g.about.order:
				_snip(g, w)
			g.cut = g.about.order.duplicate()
		"card":
			_hang(g.about.color)
	if g.about.has("door") and g.type != "sign":
		_unlock(g.about.door)


func button(which: String) -> RayButton: return _buttons.get(which)
func grip(which: String) -> Grip: return _grips.get(which)


func gadget(type: String, step := "") -> Dictionary:
	for g in _gadgets:
		if g.type == type and (step == "" or g.about.get("step", "") == step):
			return g
	return {}


func is_unlocked(id: String) -> bool:
	return _opened.has(id)


func _finish(step: String) -> void:
	steps.append(step)
	done.emit(step)


## Every frame while playing.
func update(delta: float, eye: Vector3) -> void:
	_move_doors(delta, eye)
	_look_t -= delta
	if _look_t <= 0.0:
		_look_t = 0.2
		for g in _gadgets:
			g.node.visible = g.node.global_position.distance_to(eye) < NEAR
		for d: Dictionary in _doors.values():
			d.hinge.visible = d.hinge.global_position.distance_to(eye) < 20.0
	for g in _gadgets:
		if not g.node.visible or g.node.global_position.distance_to(eye) > 1.6:
			continue
		match g.type:
			"panel": _feel_breakers(g)
			"reader": _feel_card(g)


# ------------------------------------------------------------------ building blocks

func _light(node: Node3D, from: Vector3) -> void:
	var glow := building.light_at(from) if building else Vector3.ONE * 0.8
	for part: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		if part.material_override is ShaderMaterial and part.material_override.shader == Shapes.FIGURE:
			part.material_override.set_shader_parameter("glow", glow * 0.9 + Vector3.ONE * 0.1)


## A metal box on the wall, with a darker rim and screws.
func _case(at: Node3D, size: Vector2, color := METAL) -> void:
	Shapes.block(at, Vector3(size.x, size.y, 0.05), Shapes.paint(color, 0.12), Vector3(0, 0, 0.0), 0.012)
	var screw := Shapes.paint(Color(0.7, 0.72, 0.72), 0.3)
	for x in [-1, 1]:
		for y in [-1, 1]:
			var s := Shapes.tube(at, 0.006, 0.005, 0.004, 6, screw, Vector3(x * (size.x / 2.0 - 0.026), y * (size.y / 2.0 - 0.026), 0.027))
			s.rotation.x = PI / 2.0


func _plate(at: Node3D, text: String, where: Vector3, height: float, wide: float) -> Label3D:
	Shapes.block(at, Vector3(wide, height * 1.5, 0.002), Shapes.paint(Color(0.85, 0.84, 0.78), 0.05), where - Vector3(0, 0, 0.0015))
	return Shapes.label(at, text, where, height, INK)


func _use(parent: Node3D, which: String, text: String, at: Vector3, size: Vector2, on_press: Callable) -> RayButton:
	var b := RayButton.new().setup(text, which, size.x, false, size.y)
	b.reach = REACH
	b.position = at
	b.pressed.connect(func(_value: String) -> void: on_press.call())
	parent.add_child(b)
	_buttons[which] = b
	return b


func _hold(parent: Node3D, which: String, at: Vector3, size: Vector3) -> Grip:
	var g := Grip.new().setup(size)
	g.position = at
	parent.add_child(g)
	_grips[which] = g
	return g


func _show_all() -> void:
	for g in _gadgets:
		match g.type:
			"panel": _show_breakers(g)
			"keypad": _show_keypad(g)
			"reader": _show_reader(g)
	for d: Dictionary in _doors.values():
		for lamp: ShaderMaterial in d.lamps:
			lamp.set_shader_parameter("tint", GREEN if _opened.has(d.id) else RED)


# ------------------------------------------------------------------ the locked doors

func _build_door(d: Dictionary) -> void:
	var w: float = d.w
	var h: float = level.data.doorHeight
	var plain := Level.is_plain(d.id)
	var hang := level.hinges(d.id)
	var side: float = hang.side  # where the hinges are
	var hinge := Node3D.new()
	hinge.position = Vector3(hang.hinge.x, 0, hang.hinge.y)
	add_child(hinge)
	var slab := Node3D.new()
	slab.position = Vector3(-side * w / 2.0, h / 2.0, 0)
	hinge.add_child(slab)
	Shapes.boxes(slab, [[Vector3(w - 0.02, h - 0.015, 0.05), Vector3.ZERO]], Shapes.paint(WOOD if plain else STEEL if d.id != "exit" else EXIT_STEEL, 0.1))
	var trim := Shapes.paint(Color(0.55, 0.57, 0.58), 0.3)
	var free := -side * (w / 2.0 - 0.1)  # the handle is where the hinges aren't
	var metal := []
	for z: float in [-1.0, 1.0]:
		metal.append([Vector3(w - 0.12, 0.22, 0.004), Vector3(0, -h / 2.0 + 0.16, z * 0.027)])
		metal.append([Vector3(0.045, 0.16, 0.008), Vector3(free, -0.03, z * 0.028)])
		metal.append([Vector3(0.02, 0.02, 0.05), Vector3(free, -0.03, z * 0.05)])
		metal.append([Vector3(0.14, 0.024, 0.02), Vector3(free + side * 0.05, -0.03, z * 0.075)])
		if d.has("color"):
			Shapes.block(slab, Vector3(w - 0.02, 0.09, 0.004), Shapes.paint(CARD_COLORS[d.color], 0.1, 0.25), Vector3(0, 0.42, z * 0.027))
	Shapes.boxes(slab, metal, trim)
	_doors[d.id] = {"id": d.id, "hinge": hinge, "goal": -1.0, "held": 0.0, "lamps": [], "room": d.rooms[0], "handle": null}
	_light(hinge, Vector3(d.x, 1.2, d.z - hang.into * 0.6))
	var handle := _hold(slab, d.id + ".handle", Vector3(free + side * 0.03, -0.03, 0), Vector3(0.2, 0.1, 0.22))
	_doors[d.id].handle = handle
	handle.on_take = func(hand: Hand) -> void:
		if _usable(d.id):
			_doors[d.id].goal = -1.0
			_doors[d.id].held = _angle_to(d.id, hand.palm) - level.hinges(d.id).angle
			if level.hinges(d.id).angle == 0.0:
				sounded.emit("latch")
		else:
			handle.drop()
			_rattle(d.id)
	handle.on_hold = func(hand: Hand, _delta: float) -> void:
		var pull := _angle_to(d.id, hand.palm) - float(_doors[d.id].held)
		if pull < -1.0:  # all the way round
			pull = TAU
		_swing_door(d.id, clampf(pull, 0.0, hang.wide))
		if handle.away(hand.palm) > 0.5:  # it slipped away
			handle.drop()
	handle.on_drop = func(_hand: Hand) -> void:
		if _usable(d.id) and level.hinges(d.id).angle < 0.2:
			swing_to(d.id, 0.0)
	handle.on_far = func(_hand: Hand) -> void:
		if _usable(d.id):
			use_door(d.id)
		else:
			_rattle(d.id)
	handle.glow = func(on: bool) -> void: trim.set_shader_parameter("alight", 0.6 if on else 0.0)
	if d.id == "entry" or plain:
		_opened[d.id] = true  # not locked


func _usable(id: String) -> bool:
	return _opened.has(id)


func _rattle(id: String) -> void:
	sounded.emit("rattle")
	said.emit("The way back is locked." if id == "exit" and "open" in steps else "It’s locked.")


## How far a door would be open with its handle at a spot.
func _angle_to(id: String, at: Vector3) -> float:
	var d := level.hinges(id)
	var to := Vector2(at.x, at.z) - (d.hinge as Vector2)
	return angle_difference(0.0, (d.along as Vector2).angle_to(to)) * -d.way


func _swing_door(id: String, angle: float) -> void:
	level.soften(id)
	level.swing(id, angle)
	_doors[id].hinge.rotation.y = angle * level.hinges(id).way


## Swings by itself until it's this far open.
func swing_to(id: String, angle: float) -> void:
	if _doors.has(id):
		_doors[id].goal = angle


## Opens a door, or shuts one that's open.
func use_door(id: String) -> void:
	var is_shut: bool = level.hinges(id).angle < Level.PASS and _doors[id].goal <= 0.0
	if is_shut:  # the other way, it's heard when it falls shut
		sounded.emit("latch")
	moved_door.emit(_doors[id].hinge.global_position)
	swing_to(id, level.hinges(id).wide if is_shut else 0.0)


## A guard opens a door on its way, or shuts it again.
func guard_door(id: String, on: bool) -> void:
	if not _doors.has(id) or not _usable(id) or on == level.is_open(id):
		return
	if _doors[id].handle.held_by:
		_doors[id].handle.drop()
	if on and _doors[id].goal <= 0.0:
		heard_door.emit("door-open", _doors[id].hinge.global_position)
	swing_to(id, level.hinges(id).wide if on else 0.0)


## Doors that swing by themselves, and ones that someone walks against.
func _move_doors(delta: float, eye: Vector3) -> void:
	for id: String in _doors:
		var d: Dictionary = _doors[id]
		var l := level.hinges(id)
		if d.handle.held_by:
			continue
		if d.goal < 0.0 and l.soft:
			level.settle(id, Vector2(eye.x, eye.z), Walker.RADIUS)
		if d.goal >= 0.0:
			_swing_door(id, move_toward(l.angle, d.goal, delta * 2.6))
			if l.angle == d.goal:
				d.goal = -1.0
				if l.angle == 0.0:
					heard_door.emit("door", d.hinge.global_position)
		elif l.angle > 0.05 and l.angle < Level.PASS:
			# A half open door gives way to whoever comes from the side it swings away from.
			var p := Vector2(eye.x, eye.z)
			if (p.y - l.hinge.y) * l.into < 0.0 and l.rect.grow(Walker.RADIUS + 0.04).has_point(p):
				_swing_door(id, minf(l.angle + delta * 2.0, l.wide))


## A lock opens. The door stays shut until someone opens it.
func _unlock(id: String) -> void:
	if _opened.has(id) or not _doors.has(id):
		return
	_opened[id] = true
	level.unlock(id)
	_show_all()


## Falls shut. The door to the stairs down also locks.
func shut(id: String) -> void:
	if not _doors.has(id):
		return
	if level.hinges(id).angle > 0.0:
		sounded.emit("door")
	if _doors[id].handle.held_by:
		_doors[id].handle.drop()
	level.swing(id, 0.0)
	_doors[id].goal = -1.0
	create_tween().tween_property(_doors[id].hinge, "rotation:y", 0.0, 0.25)
	if id == "exit":
		_opened.erase(id)
		level.set_door(id, true)
	_show_all()


func _lock_lamp(at: Node3D, where: Vector3, door: String) -> void:
	var m := Shapes.paint(RED, 0.4, 0.9)
	Shapes.block(at, Vector3(0.022, 0.022, 0.012), m, where, 0.004)
	if _doors.has(door):
		_doors[door].lamps.append(m)


# ------------------------------------------------------------------ fuse panels

func _build_panel(g: Dictionary) -> void:
	var at: Node3D = g.node
	var id: String = g.about.step
	_case(at, Vector2(0.68, 0.6))
	Shapes.block(at, Vector3(0.45, 0.32, 0.004), Shapes.paint(DARK, 0.05), Vector3(-0.08, -0.02, 0.026))
	_plate(at, "Fuse panel  %s" % g.about.tag, Vector3(-0.08, 0.235, 0.028), 0.045, 0.4)
	_plate(at, "For the keypad" if id == "power" else "Door %s" % g.about.label, Vector3(-0.08, -0.235, 0.028), 0.034, 0.3)
	g.on = g.about.start.duplicate()
	g.backs = []
	g.toggles = []
	for i in g.on.size():
		var x: float = -0.08 + (i - 2.5) * 0.071
		Shapes.label(at, str(i + 1), Vector3(x, 0.105, 0.03), 0.04, Color.WHITE)
		var b := _use(at, "%s.breaker%d" % [id, i], "", Vector3(x, -0.03, 0.0295), Vector2(0.05, 0.17), _flip.bind(g, i))
		b.touch = false  # a fingertip pushes the toggle itself, see _feel_breakers()
		g.backs.append(b)
		var pivot := Node3D.new()
		b.add_child(pivot)
		Shapes.block(pivot, Vector3(0.026, 0.024, 0.05), Shapes.paint(Color(0.88, 0.87, 0.82), 0.15), Vector3(0, 0, 0.022), 0.005)
		g.toggles.append(pivot)
	# The main switch: a lever to take hold of and pull down.
	Shapes.block(at, Vector3(0.1, 0.36, 0.012), Shapes.paint(DARK, 0.05), Vector3(0.255, -0.02, 0.03), 0.004)
	Shapes.label(at, "Main", Vector3(0.255, 0.235, 0.028), 0.034, INK)
	var lever := Node3D.new()
	lever.position = Vector3(0.255, -0.02, 0.035)
	lever.rotation.x = LEVER_UP
	at.add_child(lever)
	var trim := Shapes.paint(Color(0.6, 0.62, 0.62), 0.3)
	for x: float in [-0.03, 0.03]:
		Shapes.block(lever, Vector3(0.012, 0.15, 0.012), trim, Vector3(x, 0.075, 0))
	var bar := Shapes.tube(lever, 0.017, 0.017, 0.115, 8, Shapes.paint(Color(0.78, 0.1, 0.07), 0.25), Vector3(0, 0.15, 0))
	bar.rotation.z = PI / 2.0
	g.lever = lever
	var hold := _hold(lever, "%s.switch" % id, Vector3(0, 0.15, 0), Vector3(0.12, 0.05, 0.05))
	hold.on_hold = func(hand: Hand, _delta: float) -> void:
		var p := at.global_transform.affine_inverse() * hand.palm.lerp(hand.pinch_at, 0.5) - lever.position
		lever.rotation.x = clampf(atan2(maxf(p.z, 0.02), p.y) if not id in steps else LEVER_DOWN, LEVER_UP, LEVER_DOWN)
		if lever.rotation.x > LEVER_DOWN - 0.15 and not id in steps:
			hand.pulse(0.9, 0.08)
			hold.drop()
			_throw(g)
	hold.on_drop = func(_hand: Hand) -> void:
		if not id in steps:
			_swing(lever, LEVER_UP)
	hold.on_far = func(_hand: Hand) -> void:
		if not id in steps:
			_swing(lever, LEVER_DOWN)
			_throw(g)


func _swing(lever: Node3D, to: float) -> void:
	create_tween().tween_property(lever, "rotation:x", to, 0.18)


## A fingertip that moves past a toggle takes it along.
func _feel_breakers(g: Dictionary) -> void:
	if g.about.step in steps:
		return
	for hand in hands:
		if not hand.tracked or hand.holding:
			continue
		for f in 3:  # thumb, index, middle
			for i in g.toggles.size():
				var inv: Transform3D = (g.backs[i] as Node3D).global_transform.affine_inverse()
				var p := inv * hand.tips[f]
				if absf(p.x) > 0.03 or p.z > 0.056 or p.z < -0.05:
					continue
				var before := (inv * hand.last_tips[f]).y
				var edge := 0.02 if g.on[i] else -0.02
				if before > edge and p.y <= edge and g.on[i] or before < edge and p.y >= edge and not g.on[i]:
					hand.pulse(0.6, 0.02)
					_flip(g, i)


func _flip(g: Dictionary, i: int) -> void:
	if g.about.step in steps:
		return
	g.on[i] = not g.on[i]
	sounded.emit("switch")
	_show_breakers(g)


## A toggle that's up is on. The light ground says the same.
func _show_breakers(g: Dictionary) -> void:
	for i in g.on.size():
		g.toggles[i].rotation.x = -0.5 if g.on[i] else 0.5
		g.backs[i].paint(Color(0.62, 0.78, 0.6) if g.on[i] else Color(0.27, 0.28, 0.3), INK)


func _throw(g: Dictionary) -> void:
	var step: String = g.about.step
	if g.on == g.about.want:
		g.lever.rotation.x = LEVER_DOWN
		sounded.emit("power")
		_finish(step)
		if g.about.has("door"):
			_unlock(g.about.door)
		_show_all()
	else:
		sounded.emit("wrong")
		said.emit("The fuses blew. Which breakers feed the door?")
		g.on = g.about.start.duplicate()
		_show_breakers(g)
		_swing(g.lever, LEVER_UP)


# ------------------------------------------------------------------ keypads and signs

func _build_keypad(g: Dictionary) -> void:
	var at: Node3D = g.node
	var id: String = g.about.door
	_case(at, Vector2(0.3, 0.5), Color(0.33, 0.36, 0.38))
	Shapes.block(at, Vector3(0.24, 0.075, 0.006), Shapes.paint(Color(0.03, 0.06, 0.05), 0.3), Vector3(0, 0.185, 0.027))
	g.screen = Shapes.label(at, "", Vector3(0, 0.185, 0.032), 0.052, Color(0.45, 1.0, 0.62))
	g.typed = ""
	g.keys = {}
	var keys := ["1", "2", "3", "4", "5", "6", "7", "8", "9", "Del", "0"]
	for i in keys.size():
		var k: String = keys[i]
		var b := _use(at, "%s.key%s" % [id, k], k, Vector3((i % 3 - 1) * 0.082, 0.098 - (i / 3) * 0.078, 0.038), Vector2(0.068, 0.064), _type.bind(g, k))
		b.text_size(68).thick(0.014, Color(0.5, 0.51, 0.5))
		g.keys[k] = b
	_lock_lamp(at, Vector3(0.082, -0.136, 0.03), id)


func _powered(g: Dictionary) -> bool:
	return g.about.needs.all(func(n: String) -> bool: return n in steps)


func _type(g: Dictionary, k: String) -> void:
	if g.about.step in steps:
		return
	if not _powered(g):
		sounded.emit("wrong")
		said.emit("The keypad is dead. It needs power.")
		return
	var length: int = g.about.code.length()
	g.typed = g.typed.left(-1) if k == "Del" else (g.typed + k).left(length)
	sounded.emit("tap")
	if g.typed.length() == length:
		if g.typed == g.about.code:
			_finish(g.about.step)
			_unlock(g.about.door)
		else:
			g.typed = ""
			sounded.emit("wrong")
			said.emit("Wrong code")
	_show_keypad(g)


func _show_keypad(g: Dictionary) -> void:
	var length: int = g.about.code.length()
	g.screen.text = "Open" if g.about.step in steps else " ".join(g.typed.rpad(length, "–").split("")) if _powered(g) else ""
	for k: String in g.keys:
		g.keys[k].paint(Color(0.86, 0.87, 0.84) if _powered(g) else Color(0.4, 0.41, 0.42), INK)


func _build_sign(g: Dictionary) -> void:
	var at: Node3D = g.node
	Shapes.block(at, Vector3(0.44, 0.54, 0.02), Shapes.paint(DARK, 0.15), Vector3.ZERO, 0.006)
	Shapes.block(at, Vector3(0.4, 0.5, 0.004), Shapes.paint(Color(0.88, 0.86, 0.79), 0.03), Vector3(0, 0, 0.0105))
	Shapes.label(at, str(int(g.about.n)), Vector3(-0.145, 0.185, 0.0135), 0.09, INK)
	Shapes.label(at, "This door" if g.about.of == "cell" else "Door %s" % g.about.label, Vector3(0.05, 0.19, 0.0135), 0.045, INK)
	var node := Shapes.symbol(_mission.symbols[int(g.about.symbol)], 0.14, INK)
	node.position = Vector3(0, -0.045, 0.0135)
	at.add_child(node)


# ------------------------------------------------------------------ keycards

func _build_card(g: Dictionary) -> void:
	var color: String = g.about.color
	var card := _hold(self, "card-" + color, Vector3.ZERO, Vector3(0.11, 0.07, 0.03))
	# It lies on something, to be read from the front.
	card.global_transform = g.node.global_transform * Transform3D(Basis(Vector3.RIGHT, -PI / 2.0), Vector3(0, 0.003, 0))
	var paper := Shapes.paint(Color(0.93, 0.93, 0.9), 0.2, 0.15)
	var ink := Shapes.paint(CARD_COLORS[color], 0.2, 0.35)
	Shapes.block(card, Vector3(0.104, 0.066, 0.0025), paper)
	for z: float in [-1.0, 1.0]:
		Shapes.block(card, Vector3(0.104, 0.024, 0.0006), ink, Vector3(0, 0.0205, z * 0.0014))
	Shapes.label(card, "Exit" if color == "exit" else color.capitalize(), Vector3(0, -0.01, 0.0018), 0.02, INK)
	_cards[color] = {"grip": card, "ink": ink}
	card.on_take = func(hand: Hand) -> void: _take_card(color, hand)
	card.on_far = func(hand: Hand) -> void: card.take(hand)
	card.on_hold = func(hand: Hand, delta: float) -> void:
		var t := hand.aim.global_transform
		var want := Transform3D(Basis(-t.basis.z, t.basis.y, t.basis.x), hand.pinch_at - t.basis.z * 0.035)
		card.global_transform = card.global_transform.interpolate_with(want, minf(delta * 25.0, 1.0))
	card.on_drop = func(_hand: Hand) -> void: _hang(color)
	card.glow = func(on: bool) -> void: ink.set_shader_parameter("alight", 0.9 if on else 0.35)


func _take_card(color: String, _hand: Hand) -> void:
	var card: Grip = _cards[color].grip
	if card.get_parent() != self:
		card.reparent(self)
	if not "card-" + color in steps:
		sounded.emit("card")
		_finish("card-" + color)


## A card that isn't held hangs on the left sleeve, so it's never lost.
func _hang(color: String) -> void:
	var card: Grip = _cards[color].grip
	if hands.is_empty():
		card.visible = false
		return
	var hung := 0
	for c: Dictionary in _cards.values():
		if c.grip != card and c.grip.get_parent() == hands[0].wrist:
			hung += 1
	card.reparent(hands[0].wrist, false)
	card.transform = hands[0].badge(hung)


func cards() -> Array[String]:
	var out: Array[String] = []
	for color: String in _cards:
		if "card-" + color in steps:
			out.append(color)
	return out


## Puts a card into a hand: from the bag, or out of a guard's pocket.
func give_card(color: String, hand: Hand) -> void:
	if _cards.has(color):
		var card: Grip = _cards[color].grip
		if card.held_by:
			card.drop()
		card.visible = true
		card.global_position = hand.pinch_at
		card.take(hand)


# ------------------------------------------------------------------ the master key

## The locked door that a key held here would open: { door, step }, or {}.
func gate_at(at: Vector3) -> Dictionary:
	for g in _gadgets:
		if not g.type in ["keypad", "reader", "lamp"] or not g.about.has("door") or _opened.has(g.about.door):
			continue
		var handle: Vector3 = _doors[g.about.door].handle.global_position
		if g.node.global_position.distance_to(at) > 0.17 and handle.distance_to(at) > 0.15:
			continue
		for h in _gadgets:
			var step: String = h.about.get("step", "")
			if h.about.get("door", "") == g.about.door and step.begins_with("gate") and not step in steps:
				return {"door": g.about.door, "step": step}
	return {}


## Opens it without its card, code or fuse.
func open_by_key(door: String, step: String) -> void:
	sounded.emit("power")
	_finish(step)
	_unlock(door)
	_show_all()


func _build_reader(g: Dictionary) -> void:
	var at: Node3D = g.node
	var color: String = g.about.color
	_case(at, Vector2(0.17, 0.27), Color(0.2, 0.22, 0.24))
	Shapes.block(at, Vector3(0.17, 0.05, 0.004), Shapes.paint(CARD_COLORS[color], 0.2, 0.35), Vector3(0, 0.105, 0.026))
	Shapes.label(at, g.about.label, Vector3(0, 0.105, 0.03), 0.036, Color.WHITE if color != "yellow" else INK)
	g.face = _use(at, "%s.reader" % g.about.door, "Hold\ncard here", Vector3(0, -0.025, 0.03), Vector2(0.13, 0.14), _swipe.bind(g)).text_size(48)
	_lock_lamp(at, Vector3(0, -0.112, 0.03), g.about.door)
	g.was_near = false


## Bringing a card to the reader is enough, in the hand or on the sleeve.
func _feel_card(g: Dictionary) -> void:
	if _opened.has(g.about.door):
		return
	var here: Vector3 = g.face.global_position
	var near := ""
	for color: String in _cards:
		if "card-" + color in steps and _cards[color].grip.global_position.distance_to(here) < 0.13:
			if near == "" or color == g.about.color:
				near = color
	if near != "" and near != g.was_near:
		_read(g, near)
	g.was_near = near


func _swipe(g: Dictionary) -> void:
	_read(g, g.about.color if "card-" + g.about.color in steps else "")


func _read(g: Dictionary, color: String) -> void:
	var door: String = g.about.door
	if _opened.has(door):
		return
	var want: String = g.about.color
	if color != want:
		sounded.emit("wrong")
		said.emit("Locked. You need the %s card." % want if color == "" else "Wrong card. This door takes the %s one." % want)
	elif door == "exit" and not "alarm" in steps:
		sounded.emit("wrong")
		said.emit("The exit alarm is still on. Turn it off first.")
	else:
		if door == "exit":
			steps.append("open")  # the server hears about it once the player is outside
			said.emit("It’s unlocked. Out, quickly!" if level.stairs_at("exit") == null else "It’s unlocked. Take the stairs down.")
		else:
			_finish(g.about.step)
		_unlock(door)


func _show_reader(g: Dictionary) -> void:
	g.face.paint(Color(0.7, 0.88, 0.72) if _opened.has(g.about.door) else Color(0.74, 0.76, 0.76), INK)
	g.face.say("Open" if _opened.has(g.about.door) else "Hold\ncard here")


## Beside a door that a fuse panel somewhere else opens.
func _build_lamp(g: Dictionary) -> void:
	var at: Node3D = g.node
	_case(at, Vector2(0.17, 0.2), Color(0.33, 0.36, 0.38))
	Shapes.label(at, g.about.label, Vector3(0, 0.05, 0.028), 0.045, Color.WHITE)
	Shapes.label(at, "Power lock", Vector3(0, 0.005, 0.028), 0.024, Color.WHITE)
	_lock_lamp(at, Vector3(0, -0.05, 0.03), g.about.door)


# ------------------------------------------------------------------ the exit alarm

func _build_alarm(g: Dictionary) -> void:
	var at: Node3D = g.node
	_case(at, Vector2(0.68, 0.58))
	Shapes.block(at, Vector3(0.58, 0.33, 0.004), Shapes.paint(DARK, 0.05), Vector3(0, -0.005, 0.026))
	_plate(at, "Exit alarm  %s" % g.about.model, Vector3(-0.05, 0.215, 0.028), 0.045, 0.44)
	g.lamp = Shapes.paint(RED, 0.4, 0.9)
	Shapes.block(at, Vector3(0.045, 0.045, 0.02), g.lamp, Vector3(0.27, 0.215, 0.03), 0.008)
	Shapes.label(at, "Pull the wires out in order", Vector3(0, -0.235, 0.028), 0.03, INK)
	g.cut = []
	g.wires = {}
	var brass := Shapes.paint(Color(0.72, 0.6, 0.32), 0.35)
	for i in g.about.wires.size():
		var color: String = g.about.wires[i]
		var x: float = (i - (g.about.wires.size() - 1) / 2.0) * 0.112
		var ink := Shapes.paint(WIRE_COLORS[color], 0.3, 0.2)
		for y: float in [0.13, -0.095]:
			Shapes.block(at, Vector3(0.034, 0.024, 0.02), brass, Vector3(x, y, 0.036), 0.004)
		Shapes.label(at, color.capitalize(), Vector3(x, -0.135, 0.03), 0.032, Color.WHITE)
		var hold := _hold(at, "wire-" + color, Vector3(x, 0.018, 0.045), Vector3(0.03, 0.17, 0.03))
		var halves := [Shapes.tube(at, 0.0075, 0.0075, 1.0, 7, ink), Shapes.tube(at, 0.0075, 0.0075, 1.0, 7, ink)]
		g.wires[color] = {"hold": hold, "halves": halves, "x": x}
		_lay(g, color, Vector3(x, 0.018, 0.047))
		hold.on_hold = func(hand: Hand, _delta: float) -> void:
			var p := at.global_transform.affine_inverse() * hand.pinch_at
			var rest := Vector3(x, 0.018, 0.047)
			var off := (p - rest) * Vector3(1, 0.6, 1)
			off.z = maxf(off.z, 0.0)
			_lay(g, color, rest + off)
			if off.length() > 0.075:
				hand.pulse(0.9, 0.05)
				hold.drop()
				_cut_wire(g, color)
		hold.on_drop = func(_hand: Hand) -> void: _lay(g, color, Vector3(x, 0.018, 0.047))
		hold.on_far = func(_hand: Hand) -> void: _cut_wire(g, color)
		hold.glow = func(on: bool) -> void: ink.set_shader_parameter("alight", 0.8 if on else 0.2)


## Lays a wire from its upper to its lower screw, by way of a point.
func _lay(g: Dictionary, color: String, by: Vector3) -> void:
	var w: Dictionary = g.wires[color]
	if color in g.cut:
		return
	_stretch(w.halves[0], Vector3(w.x, 0.122, 0.047), by)
	_stretch(w.halves[1], by, Vector3(w.x, -0.087, 0.047))


static func _stretch(tube: Node3D, from: Vector3, to: Vector3) -> void:
	var way := to - from
	var up := way.normalized()
	var side := up.cross(Vector3.FORWARD if absf(up.z) < 0.9 else Vector3.RIGHT).normalized()
	tube.transform = Transform3D(Basis(side, up * way.length(), side.cross(up)), (from + to) / 2.0)


## Two loose ends.
func _snip(g: Dictionary, color: String) -> void:
	var w: Dictionary = g.wires[color]
	w.hold.enabled = false
	_stretch(w.halves[0], Vector3(w.x, 0.122, 0.047), Vector3(w.x + 0.02, 0.06, 0.08))
	_stretch(w.halves[1], Vector3(w.x - 0.025, -0.03, 0.075), Vector3(w.x, -0.087, 0.047))


func _cut_wire(g: Dictionary, color: String) -> void:
	if "alarm" in steps or color in g.cut:
		return
	var order: Array = g.about.order
	if order[g.cut.size()] == color:
		_snip(g, color)
		g.cut.append(color)
		sounded.emit("snip")
		if g.cut == order:
			g.lamp.set_shader_parameter("tint", GREEN)
			_finish("alarm")
	else:
		g.cut = []
		for w: String in g.wires:  # it has spare wires
			g.wires[w].hold.enabled = true
			_lay(g, w, Vector3(g.wires[w].x, 0.018, 0.047))
		said.emit("Wrong wire! They heard that. Hide!")
		siren.emit(g.node.global_position)
