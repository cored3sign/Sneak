class_name Bodies
extends Node3D
## What can be picked up, as rigid bodies: it falls, tumbles, rolls, stacks and bumps into
## things, also while it's held. The building, furniture, doors, guards and hands are there
## for it to bump into. Everything sleeps until something touches it, so it costs next to
## nothing. things.gd says what the hands do, and shows where the bodies are.

signal struck(t: Thing, speed: float)  # knocked against something, at so many metres a second
signal hit(by: Thing, whom: Guard, from: Vector3)
signal lost(t: Thing)  # out of the building

const SOLID := 1  # layers
const OBJECTS := 2
const SHEETS := 4  # paper doesn't pile up on paper, which would make it tremble
const MOVERS := 8  # doors, guards and hands
const CARTONS := 16

const MASS := {"paper": 0.01, "note": 0.01, "map": 0.02, "card": 0.02, "wad": 0.015, "pen": 0.02, "key": 0.05, "slippers": 0.3, "stapler": 0.3, "trophy": 0.35, "mug": 0.35, "can": 0.3, "carton": 2.5}
const BOUNCE := {"wad": 0.25, "pen": 0.25, "can": 0.2, "mug": 0.12, "key": 0.2, "stapler": 0.1, "trophy": 0.1}
const DRAG := {"paper": 3.0, "note": 3.0, "map": 3.0, "mug": 1.6, "can": 1.6, "pen": 4.0, "wad": 8.0}  # on turning, so that nothing rolls for ever
const ROUND := ["mug", "can"]
const FLAT := ["paper", "note", "map"]
const THIN := 0.008  # metres; anything thinner slips through things
const GLIDE := 9.0  # how much air a sheet catches with its flat side
const KNOCK := 0.5  # metres a second, below which nothing sounds
const FASTEST := 10.0  # that a hand drags something along
const FAST_CARTON := 5.0
const CRAWL := 0.15  # metres a second: what has been slower for a second is left to rest
const SWIPE := 1.3  # metres a second, from which an empty hand knocks things over; reaching for something is slower

var level: Level
var guards: Array[Guard] = []
var hands: Array[Hand] = []

var _bodies := {}  # thing -> RigidBody3D
var _props := {}  # furniture -> StaticBody3D
var _awake := {}  # thing -> its velocity before the last step
var _targets := {}  # held thing -> where the hand wants it
var _loose_for := {}  # held thing -> seconds left in which it passes through everything
var _was := {}  # thing -> where it was a step ago
var _slow := {}  # thing -> seconds that it has hardly moved
var _quiet := {}  # thing -> seconds until it may sound again
var _doors := {}  # id -> [AnimatableBody3D, the angle it's at]
var _people := {}  # guard -> AnimatableBody3D
var _fingers: Array = []  # for each hand: [palm, tip, the palm's last place]


func setup(from: Level, who: Array[Guard], with: Array[Hand]) -> Bodies:
	level = from
	guards = who
	hands = with
	_build_shell()
	for t in level.things:
		if t.can_lift():
			add(t)
		else:
			_props[t] = _prop(t)
	return self


# ------------------------------------------------------------------ what things bump into

func _build_shell() -> void:
	var shell := StaticBody3D.new()
	shell.collision_layer = SOLID
	shell.collision_mask = 0
	var add_box := func(b: AABB) -> void: _shape(shell, _box(b.size), b.get_center())
	add_box.call(AABB(Vector3(0, -0.5, 0), Vector3(level.size.x, 0.5, level.size.y)))
	add_box.call(AABB(Vector3(0, level.height, 0), Vector3(level.size.x, 0.5, level.size.y)))
	for b in level.hard():
		add_box.call(b)
	add_child(shell)
	for id: String in level.door_ids():
		var d := level.hinges(id)
		var leaf := _mover()
		_shape(leaf, _box(Vector3(d.w, level.data.doorHeight, 0.05)), Vector3(d.along.x * d.w / 2.0, level.data.doorHeight / 2.0, 0))
		leaf.position = Vector3(d.hinge.x, 0, d.hinge.y)
		leaf.rotation.y = d.angle * d.way
		_doors[id] = [leaf, d.angle]
	for g in guards:
		var body := _mover()
		var round_one := CapsuleShape3D.new()
		round_one.radius = 0.2
		round_one.height = 1.7
		_shape(body, round_one, Vector3(0, 0.87, 0))
		body.position = g.position
		_people[g] = body
	for h in hands:
		var parts := []
		for r: float in [0.04, 0.01]:
			var part := _mover()
			var ball := SphereShape3D.new()
			ball.radius = r
			_shape(part, ball)
			part.collision_layer = 0
			parts.append(part)
		_fingers.append(parts + [h.palm])


func _mover() -> AnimatableBody3D:
	var b := AnimatableBody3D.new()
	b.sync_to_physics = false
	b.collision_layer = MOVERS
	b.collision_mask = 0
	add_child(b)
	return b


## Furniture. A bin is hollow, for who throws well.
func _prop(t: Thing) -> StaticBody3D:
	var b := StaticBody3D.new()
	b.collision_layer = SOLID
	b.collision_mask = 0
	var s := t.size
	if t.k == "bin":
		var wall := 0.02
		_shape(b, _box(Vector3(s.x, wall, s.z)), Vector3(0, wall / 2.0, 0))
		for way: float in [-1.0, 1.0]:
			_shape(b, _box(Vector3(wall, s.y, s.z)), Vector3(way * (s.x - wall) / 2.0, s.y / 2.0, 0))
			_shape(b, _box(Vector3(s.x, s.y, wall)), Vector3(0, s.y / 2.0, way * (s.z - wall) / 2.0))
	elif t.k == "chair":
		_shape(b, _box(Vector3(s.x, 0.08, s.z)), Vector3(0, Thing.SEAT - 0.01, 0))
		_shape(b, _box(Vector3(0.08, 0.36, 0.08)), Vector3(0, 0.25, 0))
		_shape(b, _box(Vector3(0.42, 0.46, 0.06)), Vector3(0, 0.8, -0.27))
	else:
		_shape(b, _box(s), Vector3(0, s.y / 2.0, 0))
	b.transform = t.pose()
	add_child(b)
	return b


static func _box(size: Vector3) -> BoxShape3D:
	var s := BoxShape3D.new()
	s.size = size
	return s


static func _shape(on: Node3D, shape: Shape3D, at := Vector3.ZERO, turn := Basis()) -> void:
	var c := CollisionShape3D.new()
	c.shape = shape
	c.transform = Transform3D(turn, at)
	on.add_child(c)


# ------------------------------------------------------------------ what can be picked up

## A body has its middle in the middle of the thing, whose own place is its underside.
static func _middle(t: Thing) -> Vector3: return Vector3(0, t.size.y / 2.0, 0)
static func _to_body(t: Thing, pose: Transform3D) -> Transform3D: return pose * Transform3D(Basis(), _middle(t))


func add(t: Thing) -> void:
	var b := RigidBody3D.new()
	b.mass = MASS.get(t.k, 0.2)
	b.continuous_cd = t.k != "carton"
	b.can_sleep = true
	var skin := PhysicsMaterial.new()
	skin.friction = 0.7 if not t.k in ["card", "pen"] else 0.45
	skin.bounce = BOUNCE.get(t.k, 0.0)
	b.physics_material_override = skin
	b.linear_damp = 0.05
	b.angular_damp = DRAG.get(t.k, 0.4)
	var size := t.size
	if t.k == "wad":
		var ball := SphereShape3D.new()
		ball.radius = size.y / 2.0
		_shape(b, ball)
	elif t.k in ROUND or t.k == "pen":
		var tube := CylinderShape3D.new()
		tube.radius = (size.x if t.k != "pen" else size.y) / 2.0
		tube.height = size.y if t.k != "pen" else size.x
		_shape(b, tube, Vector3.ZERO, Basis(Vector3.BACK, PI / 2.0) if t.k == "pen" else Basis())
	else:
		var thick := maxf(size.y, THIN)
		_shape(b, _box(Vector3(size.x, thick, size.z)), Vector3(0, (thick - size.y) / 2.0, 0))
	b.transform = _to_body(t, t.pose())
	b.sleeping = true
	_bodies[t] = b
	_layers(t, true)
	b.sleeping_state_changed.connect(func() -> void:
		if not b.sleeping and not _awake.has(t):
			_awake[t] = b.linear_velocity)
	add_child(b)


## What's hidden under something isn't there for other things until it's uncovered.
func hide_thing(t: Thing, hidden: bool) -> void:
	_bodies[t].freeze = hidden
	_layers(t, not hidden)
	if not hidden:
		wake(t)


func _layers(t: Thing, on: bool) -> void:
	var b: RigidBody3D = _bodies[t]
	var sheet: bool = t.k in FLAT
	b.collision_layer = 0 if not on else SHEETS if sheet else CARTONS if t.k == "carton" else OBJECTS
	b.collision_mask = 0 if not on else SOLID | MOVERS | CARTONS | (0 if sheet else OBJECTS)


func remove(t: Thing) -> void:
	if not _bodies.has(t):
		return
	_wake_around(t)
	_bodies[t].queue_free()
	for d: Dictionary in [_bodies, _awake, _targets, _loose_for, _was, _slow, _quiet]:
		d.erase(t)


func has(t: Thing) -> bool: return _bodies.has(t)
func moving() -> Array: return _awake.keys()
func is_moving(t: Thing) -> bool: return _awake.has(t)
func speed(t: Thing) -> float: return _bodies[t].linear_velocity.length()


func wake(t: Thing) -> void:
	_bodies[t].sleeping = false
	if not _awake.has(t):
		_awake[t] = Vector3.ZERO


## What lay on it or leaned against it has to notice that it's gone.
func _wake_around(t: Thing) -> void:
	var area := t.box_now().grow(0.04)
	for u: Thing in _bodies:
		if u != t and not _bodies[u].freeze and not _awake.has(u) and area.intersects(u.box_now()):
			wake(u)


## Where the body is, as the thing's own place.
func pose_of(t: Thing) -> Transform3D:
	var at: Transform3D = _bodies[t].global_transform
	at.basis = at.basis.orthonormalized()
	return at * Transform3D(Basis(), -_middle(t))


## Puts the body, or a piece of furniture, where the thing is said to be.
func put(t: Thing) -> void:
	if _props.has(t):
		_props[t].global_transform = t.pose()
		return
	if not _bodies.has(t):
		return
	var b: RigidBody3D = _bodies[t]
	b.global_transform = _to_body(t, t.pose())
	b.linear_velocity = Vector3.ZERO
	b.angular_velocity = Vector3.ZERO
	_was.erase(t)
	if not b.freeze:
		wake(t)
		_awake[t] = Vector3.ZERO


# ------------------------------------------------------------------ in a hand

## From afar it comes to the hand without catching on what's in between.
func take(t: Thing, from_afar := false) -> void:
	var b: RigidBody3D = _bodies[t]
	if b.freeze:
		hide_thing(t, false)
	_wake_around(t)
	b.gravity_scale = 0.0
	b.can_sleep = false
	b.linear_damp = 0.0
	_targets[t] = t.pose()
	_loose_for[t] = 0.5 if from_afar else 0.0
	_layers(t, not from_afar)
	wake(t)


func aim(t: Thing, at: Transform3D) -> void:
	_targets[t] = at


func let_go(t: Thing, v: Vector3, twist: Vector3) -> void:
	var b: RigidBody3D = _bodies[t]
	_targets.erase(t)
	_loose_for.erase(t)
	_layers(t, true)
	b.gravity_scale = 1.0
	b.can_sleep = true
	b.linear_damp = 0.05
	b.linear_velocity = v
	b.angular_velocity = twist
	wake(t)
	_awake[t] = v


## Goes after the hand as fast as it can, but not through anything.
func _steer(t: Thing, b: RigidBody3D, delta: float) -> void:
	var to: Transform3D = _to_body(t, _targets[t])
	var off := to.origin - b.global_position
	if _loose_for[t] > 0.0:
		_loose_for[t] -= delta
		if _loose_for[t] <= 0.0 or off.length() < 0.06:
			_loose_for[t] = 0.0
			_layers(t, true)
	b.linear_velocity = (off / delta).limit_length(FAST_CARTON if t.k == "carton" else FASTEST)
	var q := (to.basis.orthonormalized() * b.global_basis.orthonormalized().inverse()).get_rotation_quaternion()
	if q.w < 0.0:
		q = -q
	var angle := q.get_angle()
	b.angular_velocity = (q.get_axis() * angle / delta).limit_length(25.0) if angle > 0.001 else Vector3.ZERO


# ------------------------------------------------------------------ every step

func _physics_process(delta: float) -> void:
	_move_others(delta)
	for t: Thing in _quiet.keys():
		_quiet[t] -= delta
		if _quiet[t] <= 0.0:
			_quiet.erase(t)
	for t: Thing in _awake.keys():
		var b: RigidBody3D = _bodies[t]
		var held := _targets.has(t)
		# A ball never quite stops, nor does what's wedged in somewhere. While something is held,
		# this could be lying on it.
		_slow[t] = _slow.get(t, 0.0) + delta if _targets.is_empty() and b.linear_velocity.length() < CRAWL and b.angular_velocity.length() < 3.0 else 0.0
		if _slow[t] > 1.0:
			b.sleeping = true
		if b.sleeping and not held:
			_awake.erase(t)
			_was.erase(t)
			_slow.erase(t)
			continue
		var before: Vector3 = _awake[t]
		var knock := (b.linear_velocity - before - (Vector3.ZERO if held else Vector3.DOWN * 9.8 * delta)).length()
		if knock > (KNOCK if not held else 1.0) and not _quiet.has(t) and (not held or before.length() > 1.0 and _loose_for[t] <= 0.0):
			_quiet[t] = 0.12
			struck.emit(t, knock)
			if not _bodies.has(t):
				continue
		if held:
			_steer(t, b, delta)
		elif not _fall(t, b, delta):
			continue
		_awake[t] = b.linear_velocity


## False if it's gone.
func _fall(t: Thing, b: RigidBody3D, delta: float) -> bool:
	var at := b.global_position
	if at.y < -0.6 or at.x < -0.3 or at.z < -0.3 or at.x > level.size.x + 0.3 or at.z > level.size.y + 0.3:
		lost.emit(t)
		return false
	if t.k in FLAT and b.linear_velocity.length() > 0.4:  # sails down, and turns its flat side to the air
		var v := b.linear_velocity
		var n := b.global_basis.y
		b.linear_velocity = v - n * v.dot(n) * minf(GLIDE * delta, 1.0)
		if v.length() > 0.6:
			b.angular_velocity += n.cross(Vector3.UP if n.y > 0.0 else Vector3.DOWN) * delta * 14.0
	if _was.has(t) and b.linear_velocity.length() > 1.0:
		var whom := _guard_between(_was[t], at)
		if whom and Vector2(at.x - _was[t].x, at.z - _was[t].z).dot(Vector2(whom.position.x - at.x, whom.position.z - at.z)) > 0.0:  # not one that bounces off
			_was.erase(t)
			hit.emit(t, whom, at - _awake[t])
			return _bodies.has(t)
	_was[t] = at
	return true


func _guard_between(a: Vector3, b: Vector3) -> Guard:
	for g in guards:
		var near := Geometry3D.get_closest_point_to_segment(Vector3(g.position.x, clampf(a.y, 0.0, 1.8), g.position.z), a, b)
		if near.y < 1.85 and Vector2(near.x - g.position.x, near.z - g.position.z).length() < 0.32:
			return g
	return null


func _move_others(delta: float) -> void:
	for id: String in _doors:
		var d := level.hinges(id)
		if d.angle != _doors[id][1]:
			_doors[id][1] = d.angle
			_doors[id][0].rotation.y = d.angle * d.way
	for g: Guard in _people:
		if _people[g].position != g.position:
			_people[g].position = g.position
	for i in hands.size():
		var h := hands[i]
		var speed_now: float = h.palm.distance_to(_fingers[i][2]) / delta
		_fingers[i][2] = h.palm
		# A pointing finger pokes, and a quick hand sweeps things aside. A slow open one is about to take something.
		var pokes := h.tracked and h.holding == null and h.gripping and not h.pinching
		var sweeps := h.tracked and h.holding == null and speed_now > SWIPE and speed_now < 12.0
		_fingers[i][0].collision_layer = MOVERS if sweeps else 0
		_fingers[i][1].collision_layer = MOVERS if sweeps or pokes else 0
		_fingers[i][0].global_position = h.palm
		_fingers[i][1].global_position = h.tips[1]
