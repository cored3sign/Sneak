class_name Things
extends Node3D
## Everything on a floor that can be moved. Big things are pushed by walking against
## them, dragged, or lifted if they're light; small ones are picked up, thrown, and land
## on whatever is under them. All of it that came with the building is one mesh, moved
## by a small picture that the shader reads, so it costs one draw call.

signal heard(at: Vector3, radius: float, which: String, volume: float)  # something scrapes, falls or breaks the silence
signal found(t: Thing)  # a hidden thing is in someone's hand for the first time
signal hit(by: Thing, whom: Guard, from: Vector3)
signal bagged(t: Thing)  # let go of, and not to be lost
signal lost(t: Thing)  # fell where nobody can get it

const REACH := 2.0  # metres, for pointing at small things
const CLOSE := 0.11
const FALL := 9.8
const THROW := 1.25  # a throw in VR feels weak without a little help
const LOUD := {"paper": 0.0, "note": 0.0, "map": 0.0, "card": 0.0, "wad": 4.0, "pen": 5.0, "key": 5.5, "slippers": 3.5, "stapler": 7.0, "trophy": 7.5, "mug": 8.0, "can": 8.0}  # metres, at a good throw
const SOUNDS := {"paper": "paper", "note": "paper", "map": "paper", "wad": "wad", "pen": "tick", "key": "tick", "slippers": "thud", "stapler": "clatter", "trophy": "clatter", "mug": "clink", "can": "clatter"}
const SCRAPES := {"chair": 2.6, "bin": 2.0, "plant": 2.5, "carton": 2.2, "files": 5.5, "cabinet": 6.0, "cooler": 5.5}  # metres
const BOUNCE := {"wad": 0.3, "paper": 0.0, "note": 0.0, "map": 0.0, "slippers": 0.1}

var level: Level
var building: Building
var guards: Array[Guard] = []
var hands: Array[Hand] = []
var carriers: Array[Carrier] = []
var keep := Callable()  # (thing) -> bool: it's let go of over the bag
var quiet := 1.0  # part of the usual noise, while the player is low

var _mesh := MeshInstance3D.new()
var _image: Image
var _places: ImageTexture
var _dirty := false
var _count := 0  # in the mesh
var _first: PackedFloat32Array = []  # how bright it was where each stood at first
var _blobs := MultiMeshInstance3D.new()
var _big: Array[Thing] = []
var _air: Array[Thing] = []  # flying or falling
var _speeds := {}  # thing -> Vector3
var _twists := {}  # thing -> Vector3, radians a second
var _still := {}  # pushed thing -> seconds since it last moved
var _rolled := {}  # thing -> metres since the last noise
var _pulse := 0.0


## The handle that a hand takes: it's put on whatever is nearest, just before.
class Carrier extends Grip:
	var thing: Thing
	var from := Transform3D()  # of the thing, as seen from the hand
	var spot := Vector2.ZERO  # where on a big thing it's held
	var trail: Array = []  # [time, place], for throwing
	var fresh := false  # not both buttons yet, for crumpling

	func away(at: Vector3) -> float:  # puzzles go first
		return super(at) + 0.012


func setup(from: Level, rooms: Building, with: Array[Hand], who: Array[Guard]) -> Things:
	level = from
	building = rooms
	hands = with
	guards = who
	for i in 2:
		var c := Carrier.new()
		c.enabled = false
		c.on_take = _take.bind(c)
		c.on_hold = _hold.bind(c)
		c.on_drop = _drop.bind(c)
		c.on_far = func(hand: Hand) -> void: c.take(hand)
		c.glow = func(on: bool) -> void: _glow(c.thing, on)
		add_child(c)
		carriers.append(c)
	_count = level.things.size()
	if _count == 0 or rooms._things.is_empty():
		return self
	_draw_all(rooms._things)
	rooms._things = []
	return self


func _draw_all(made: Array) -> void:
	var marks := PackedVector2Array()
	var part := PackedVector2Array()
	var list: Array = level.data.things
	var before := int(list[0].v[0])
	_image = Image.create(3, _count, false, Image.FORMAT_RGBAF)
	for t in level.things:
		part.resize(int(list[t.n].v[1]) - before - marks.size())
		part.fill(Vector2(t.n, 0))
		marks.append_array(part)
		_first.append(maxf(_bright(t.place), 0.02))
		_write(t)
		if t.is_big():
			_big.append(t)
	_mesh.mesh = Building.to_mesh(made, marks)
	_places = ImageTexture.create_from_image(_image)
	var material := ShaderMaterial.new()
	material.shader = preload("res://shaders/things.gdshader")
	material.set_shader_parameter("places", _places)
	_mesh.material_override = material
	_mesh.custom_aabb = AABB(Vector3(-2, -1, -2), Vector3(level.size.x + 4, 5, level.size.y + 4))
	add_child(_mesh)
	var quad := PlaneMesh.new()
	quad.size = Vector2.ONE
	var shade := ShaderMaterial.new()
	shade.shader = preload("res://shaders/blob.gdshader")
	quad.material = shade
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = quad
	multi.instance_count = _big.size()
	_blobs.multimesh = multi
	_blobs.custom_aabb = _mesh.custom_aabb
	add_child(_blobs)
	for t in _big:
		_shade(t)


func _bright(at: Vector3) -> float:
	var c := building.light_at(at)
	return (c.x + c.y + c.z) / 3.0


## Puts the shadow where something stands.
func _shade(t: Thing) -> void:
	var i := _big.find(t)
	if i < 0:
		return
	var under: float = level.below(t.place, t)[0] if t.held_by or t in _air else t.place.y
	var fade := clampf(1.0 - (t.place.y - under), 0.0, 1.0)
	var wide := 0.0 if t.gone else (1.16 if t.k != "chair" else 0.95) * fade
	_blobs.multimesh.set_instance_transform(i, Transform3D(Basis(Vector3.UP, t.turn) * Basis.from_scale(Vector3(t.size.x * wide + 0.001, 1, t.size.z * wide + 0.001)), Vector3(t.place.x, under + 0.004 + i % 5 * 0.0004, t.place.z)))


func _write(t: Thing, glow := 0.0) -> void:
	if t.node:
		t.node.global_transform = t.pose()
		Models.light(t.node, building.light_at(t.place) * 0.9 + Vector3.ONE * (0.1 + glow * 0.4))
		return
	if t.n < 0:
		return
	var pose := t.pose()
	var q := pose.basis.get_rotation_quaternion()
	_image.set_pixel(0, t.n, Color(pose.origin.x, pose.origin.y, pose.origin.z, clampf(_bright(t.place) / _first[t.n], 0.05, 6.0)))
	_image.set_pixel(1, t.n, Color(q.x, q.y, q.z, q.w))
	_image.set_pixel(2, t.n, Color(0.0 if t.gone else 1.0, glow, 0, 0))
	_dirty = true


## Lamps went on or off.
func relight() -> void:
	for t in level.things:
		if not t.gone:
			_write(t)


# ------------------------------------------------------------------ hidden things and the bag

## Puts something into the building that isn't part of its mesh.
func add(item: Dictionary, at: Vector3, turn := 0.0) -> Thing:
	var t := Thing.new().setup(item.k, Models.SIZES[item.k], at, turn)
	t.find = item
	t.node = Models.make(item, item.get("level", level))
	add_child(t.node)
	level.add_thing(t)
	_write(t)
	return t


## Hides what the mission says, but not what was found already.
func hide_finds(list: Array, already: Array) -> void:
	for f: Dictionary in list:
		if f.id in already:
			continue
		var t := add(f, Level.to_place(f.at) + Vector3(0, 0.001 if f.under == "carton" else 0.0, 0), f.turn)
		for u in level.things:
			if u != t and u.n >= 0 and u.k == ("paper" if f.under == "sheet" else "carton") and Vector2(u.place.x - t.place.x, u.place.z - t.place.z).length() < 0.03 and absf(u.place.y - t.place.y) < 0.02:
				t.cover = u
				if f.under == "sheet":  # so that it doesn't show through
					u.place.y += 0.005
					_write(u)


## Takes something out of the building, for good or into the bag.
func remove(t: Thing) -> void:
	for c in carriers:
		if c.thing == t and c.held_by:
			c.on_drop = Callable()
			c.drop()
			c.on_drop = _drop.bind(c)
			c.thing = null
	_air.erase(t)
	level.remove_thing(t)
	if t.node:
		t.node.queue_free()
		t.node = null
		level.things.erase(t)
	else:
		_write(t)
	_shade(t)


## Puts something from the bag into a hand.
func give(item: Dictionary, hand: Hand) -> Thing:
	var t := add(item, hand.palm)
	var c := carriers[0] if carriers[0].held_by == null else carriers[1]
	c.thing = t
	c.enabled = true
	c.global_position = hand.palm
	c.take(hand)
	return t


## What a hand holds, or null.
func held(hand: Hand) -> Thing:
	for c in carriers:
		if c.held_by == hand:
			return c.thing
	return null


# ------------------------------------------------------------------ hands

## Before the hands do anything: puts the carriers on what they could take.
func aim() -> void:
	_frame += 1
	if _frame % 6 == 1:
		_around.clear()
		var here := get_viewport().get_camera_3d().global_position if get_viewport().get_camera_3d() else hands[0].palm
		for t in level.things:
			if not t.gone and t.place.distance_squared_to(here) < 12.0:
				_around.append(t)
	for i in hands.size():
		var hand := hands[i]
		var c := carriers[i]
		if c.held_by:  # the other hand has it
			c = carriers[1 - i]
		if c.held_by or hand.holding or not hand.tracked:
			continue
		var best := _nearest(hand)
		if best == null:
			best = _pointed_at(hand)
		if c.thing != best:
			_glow(c.thing, false)
		c.thing = best
		c.enabled = best != null
		if best:
			var pose := best.pose()
			c.size = best.size if best.is_big() else best.size.max(Vector3.ONE * 0.03)
			c.global_transform = Transform3D(pose.basis, pose * Vector3(0, best.size.y / 2.0, 0))


func _can_take(t: Thing) -> bool:
	return not t.gone and t.held_by == null and not (t.cover and not t.cover.gone and t.cover.held_by == null and t.cover.place.distance_to(t.place) < 0.13)


func _nearest(hand: Hand) -> Thing:
	var best: Thing = null
	var close := CLOSE
	for t in _around:
		if absf(t.place.x - hand.palm.x) > 0.9 or absf(t.place.z - hand.palm.z) > 0.9 or not _can_take(t):
			continue
		var pose := t.pose()
		var box := AABB(Vector3(-t.size.x / 2.0, 0, -t.size.z / 2.0), t.size)
		var d := INF
		for p: Vector3 in [hand.pinch_at, hand.palm]:
			var q := pose.affine_inverse() * p
			d = minf(d, q.distance_to(q.clamp(box.position, box.end)))
		d += 0.03 if t.is_big() else 0.0  # small things that lie on it go first
		if d < close:
			close = d
			best = t
	return best


func _pointed_at(hand: Hand) -> Thing:
	var pose := hand.aim.global_transform
	var ahead := -pose.basis.z
	var best: Thing = null
	var least := 0.07
	for t in _around:
		if t.is_big() or not _can_take(t):
			continue
		var to := t.place - pose.origin
		var along := to.dot(ahead)
		if along < 0.2 or along > REACH:
			continue
		var off := (to - ahead * along).length() / (0.6 + along * 0.4)
		if off < least and level.sees(pose.origin, t.place + Vector3(0, 0.05, 0)):
			least = off
			best = t
	return best


func _glow(t: Thing, on: bool) -> void:
	if t and not t.gone:
		_write(t, 1.0 if on else 0.0)


func _take(hand: Hand, c: Carrier) -> void:
	var t := c.thing
	if t == null:
		c.drop()
		return
	_air.erase(t)
	level._put_on(t, null)
	t.held_by = hand
	t.kicked = false
	c.trail.clear()
	c.fresh = true
	if t.is_big():
		var yaw := _yaw(hand)
		c.from = Transform3D(Basis(Vector3.UP, t.turn - yaw), (t.place - hand.palm).rotated(Vector3.UP, -yaw))
		c.spot = (Vector2(hand.palm.x, hand.palm.z) - t.flat()).rotated(t.turn)
		if t.is_heavy():
			level.rest_thing(t)
	else:
		t.loose = true
		heard.emit(t.place, 0.0, "paper" if t.k in ["paper", "note", "map"] else "tick", -14.0)
		if t.find.has("id") and not t.find.get("known", false):
			t.find.known = true
			found.emit(t)


static func _yaw(hand: Hand) -> float:
	var ahead := -hand.aim.global_basis.z
	return atan2(-ahead.x, -ahead.z) if Vector2(ahead.x, ahead.z).length() > 0.2 else 0.0


func _hold(hand: Hand, delta: float, c: Carrier) -> void:
	var t := c.thing
	if t == null:
		return
	c.global_position = t.place
	if t.is_big():
		_drag(t, hand, delta, c)
		return
	if t.k == "paper" and hand.pinching and hand.gripping:
		if not c.fresh:
			_crumple(t)
	else:
		c.fresh = false
	var a := hand.aim.global_basis
	var at := hand.pinch_at if hand.pinching and not hand.gripping else hand.palm.lerp(hand.pinch_at, 0.4)
	var turn := a
	if t.k in ["paper", "note", "map"]:  # held up to be read
		var eye: Vector3 = get_viewport().get_camera_3d().global_position if get_viewport().get_camera_3d() else at + Vector3.UP
		var out := (eye - at).normalized()
		var up := (a.y - a.z * 0.6)
		up = (up - out * up.dot(out)).normalized()
		turn = Basis(up.cross(out).normalized(), out, -up)
		at += up * t.size.z * 0.42
	elif t.k == "card":
		turn = Basis(-a.z, a.x, a.y).orthonormalized()
		at -= a.z * 0.035
	else:
		at -= a.y * t.size.y * 0.5
	var k := minf(delta * 25.0, 1.0)
	t.spin = Basis(t.spin.orthonormalized().get_rotation_quaternion().slerp(turn.orthonormalized().get_rotation_quaternion(), k)) if t.loose else turn
	t.place = t.place.lerp(at, k)
	c.trail.append([_clock, t.place])
	if c.trail.size() > 7:
		c.trail.pop_front()
	_write(t)


var _clock := 0.0
var _frame := 0
var _around: Array[Thing] = []  # what a hand could get to


## Big things follow the hand as well as walls and their own weight allow.
func _drag(t: Thing, hand: Hand, delta: float, c: Carrier) -> void:
	var p := Vector2(hand.palm.x, hand.palm.z)
	if t.is_heavy() or t.k == "chair":
		var grabbed := t.flat() + c.spot.rotated(-t.turn)
		var by := p - grabbed
		if by.length() > 0.7:
			c.drop()
			return
		if by.length() > 0.004:
			level.nudge(t, by.limit_length((Level.HEAVY_SPEED if t.is_heavy() else 2.5) * delta), grabbed)
		return
	var yaw := _yaw(hand)
	var want := hand.palm + c.from.origin.rotated(Vector3.UP, yaw)
	if want.distance_to(t.place) > 0.9:
		c.drop()
		return
	var to := t.place.lerp(want, minf(delta * 14.0, 1.0))
	to.y = maxf(to.y, 0.0)
	var turned := lerp_angle(t.turn, yaw + c.from.basis.get_euler().y, minf(delta * 10.0, 1.0))
	for way: Array in [[to, turned], [to, t.turn], [Vector3(t.place.x, to.y, t.place.z), t.turn], [Vector3(to.x, t.place.y, t.place.z), t.turn], [Vector3(t.place.x, t.place.y, to.z), t.turn]]:
		if level.shift(t, way[0], way[1]):
			break


func _crumple(t: Thing) -> void:
	heard.emit(t.place, 1.2, "crumple", -4.0)
	t.k = "wad"
	t.size = Models.SIZES.wad
	if t.node:
		t.node.queue_free()
	else:  # the sheet in the building's mesh is gone
		t.gone = true
		_write(t)
		t.gone = false
		t.n = -1
	t.node = Models.make({"k": "wad"})
	add_child(t.node)
	_write(t)


func _drop(_hand: Hand, c: Carrier) -> void:
	var t := c.thing
	c.thing = null
	c.enabled = false
	if t == null or t.gone:
		return
	t.held_by = null
	if t.is_big():
		t.soft = true
		if t.is_heavy():
			level.rest_thing(t)
		if t.place.y > 0.01:
			_speeds[t] = Vector3.ZERO
			_air.append(t)
		return
	if t.find.has("id") or keep.is_valid() and keep.call(t):
		bagged.emit(t)
		return
	var v := Vector3.ZERO
	if c.trail.size() > 2:
		var first: Array = c.trail[0]
		var last: Array = c.trail[-1]
		v = (last[1] - first[1]) / maxf(last[0] - first[0], 0.001)
	var eye: Vector3 = get_viewport().get_camera_3d().global_position if get_viewport().get_camera_3d() else t.place
	if not level.sees(eye, t.place, true) and eye.distance_to(t.place) < 2.0:  # not through a wall
		var stop := level.strike(eye, t.place)
		if not stop.is_empty():
			t.place = (stop[0] as Vector3).lerp(eye, 0.1)
			v = Vector3.ZERO
	throw(t, v * THROW if v.length() > 0.6 else v * 0.5)


func throw(t: Thing, v: Vector3) -> void:
	t.loose = true
	_speeds[t] = v
	_twists[t] = Vector3(v.z, 0.6 * v.length(), -v.x) * (1.0 if v.length() > 0.8 else 0.0) * 2.0
	if not t in _air:
		_air.append(t)


# ------------------------------------------------------------------ every frame

func update(delta: float, head: Vector3) -> void:
	_clock += delta
	_pulse -= delta
	for t: Thing in _air.duplicate():
		if t.is_big():
			_sink(t, delta)
		else:
			_fly(t, delta)
	level.settle_things(Vector2(head.x, head.z), Walker.RADIUS)
	for t in level.stirred:
		_write(t)
		if not t.is_big():
			continue
		_shade(t)
		if not t in _air and t.on == null and (t.place.y < 0.05):
			_rolled[t] = _rolled.get(t, 0.0) + 1.0
			_still[t] = 0.0
	level.stirred.clear()
	for t: Thing in _still.keys():
		_still[t] += delta
		if _still[t] <= delta * 1.5 and _pulse <= 0.0 and _rolled.get(t, 0.0) > 3.0:
			_pulse = 0.32
			_rolled[t] = 0.0
			heard.emit(t.place, 0.0 if t.kicked else SCRAPES.get(t.k, 2.0) * quiet, "roll" if t.k == "chair" else "scrape", (-2.0 if t.is_heavy() else -10.0) + linear_to_db(quiet))
		if _still[t] > 0.35:
			_still.erase(t)
			_rolled.erase(t)
			level.rest_thing(t)
	if _dirty:
		_dirty = false
		_places.update(_image)


## A lifted carton that was let go of comes straight down.
func _sink(t: Thing, delta: float) -> void:
	var v: float = _speeds[t].y - FALL * delta
	var under := [0.0, null]
	var h := t.half() * 0.8
	for q: Vector2 in [Vector2.ZERO, h, -h, Vector2(h.x, -h.y), Vector2(-h.x, h.y)]:
		var p := t.flat() + q.rotated(-t.turn)
		var got := level.below(Vector3(p.x, t.place.y + 0.02, p.y), t)
		if got[0] > under[0] or q == Vector2.ZERO:
			under = got if got[0] >= under[0] else under
	var y := t.place.y + v * delta
	_speeds[t] = Vector3(0, v, 0)
	if y <= under[0]:
		_air.erase(t)
		_speeds.erase(t)
		level.place_thing(t, Vector3(t.place.x, under[0], t.place.z), t.turn)
		level._put_on(t, under[1])
		if v < -0.6:
			heard.emit(t.place, clampf(-v * 2.2, 2.0, 7.0), "thud", clampf(-14.0 - v * 3.0, -12.0, 0.0))
	else:
		level.place_thing(t, Vector3(t.place.x, y, t.place.z), t.turn)


## Small things bounce off walls and come to rest on top of something.
func _fly(t: Thing, delta: float) -> void:
	var v: Vector3 = _speeds[t]
	var flutter: bool = t.k in ["paper", "note", "map"]
	v.y -= FALL * delta
	if flutter:
		v *= 1.0 - minf(delta * 3.5, 1.0)
		v.y = maxf(v.y, -1.1)
	var left := delta
	for again in 3:
		var to := t.place + v * left
		var whom := _guard_between(t.place, to)
		if whom:
			heard.emit(t.place, LOUD.get(t.k, 4.0) * 0.6, SOUNDS.get(t.k, "tick"), -8.0)
			hit.emit(t, whom, t.place - v)
			v = Vector3(-v.x * 0.2, 0.0, -v.z * 0.2)
			break
		var stop := level.strike(t.place, to)
		if stop.is_empty():
			t.place = to
			break
		var normal: Vector3 = stop[1]
		var speed := -v.dot(normal)
		left *= 1.0 - clampf(t.place.distance_to(stop[0]) / maxf(t.place.distance_to(to), 0.0001), 0.0, 1.0)
		t.place = (stop[0] as Vector3) + normal * 0.0015
		_land(t, speed)
		if normal.y > 0.5 and (speed < 1.3 or BOUNCE.get(t.k, 0.4) == 0.0):
			_rest(t, (stop[0] as Vector3).y, stop[2])
			return
		v = (v - normal * v.dot(normal)) * 0.7 + normal * speed * BOUNCE.get(t.k, 0.4)
		_twists[t] = _twists.get(t, Vector3.ZERO) * 0.6
	_speeds[t] = v
	var twist: Vector3 = _twists.get(t, Vector3.ZERO)
	if twist.length() > 0.01:
		t.spin = Basis(twist.normalized(), twist.length() * delta) * t.spin
	elif flutter:
		t.spin = Basis(t.spin.get_rotation_quaternion().slerp(Quaternion(Vector3.UP, _heading(t.spin)), minf(delta * 5.0, 1.0)))
	_write(t)
	if t.place.y < -0.5 or t.place.x < -1.0 or t.place.x > level.size.x + 1.0:
		_air.erase(t)
		lost.emit(t)


func _land(t: Thing, speed: float) -> void:
	if speed > 0.5:
		var share := clampf(speed / 4.5, 0.15, 1.2)
		heard.emit(t.place, LOUD.get(t.k, 4.0) * share, SOUNDS.get(t.k, "tick"), linear_to_db(share) - 2.0)


static func _heading(b: Basis) -> float:
	return atan2(b.z.x, b.z.z) if Vector2(b.z.x, b.z.z).length() > 0.1 else atan2(-b.y.x, -b.y.z)


func _rest(t: Thing, y: float, under: Thing) -> void:
	_air.erase(t)
	_speeds.erase(t)
	_twists.erase(t)
	t.turn = _heading(t.spin)
	t.loose = false
	t.place.y = y + (0.001 + randf() * 0.0015 if t.size.y < 0.005 else 0.0)
	level._put_on(t, under)
	_write(t)
	if t.place.z < -0.2 or t.place.z > level.size.y + 0.2:  # on the stairs, or in the street
		lost.emit(t)


func _guard_between(a: Vector3, b: Vector3) -> Guard:
	for g in guards:
		var near := Geometry3D.get_closest_point_to_segment(Vector3(g.position.x, clampf(a.y, 0.0, 1.8), g.position.z), a, b)
		if near.y < 1.85 and Vector2(near.x - g.position.x, near.z - g.position.z).length() < 0.24:
			return g
	return null
