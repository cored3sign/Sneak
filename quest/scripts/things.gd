class_name Things
extends Node3D
## Everything on a floor that can be moved: small things and cartons are picked up, thrown,
## and fall as bodies.gd works out; guards kick chairs aside. All of it that came with the
## building is one mesh, moved by a small picture that the shader reads, so it costs one
## draw call.

signal heard(at: Vector3, radius: float, which: String, volume: float)  # something falls or breaks the silence
signal found(t: Thing)  # a hidden thing is in someone's hand for the first time
signal hit(by: Thing, whom: Guard, from: Vector3)
signal bagged(t: Thing)  # let go of, and not to be lost
signal lost(t: Thing)  # fell where nobody can get it

const REACH := 2.0  # metres, for pointing at small things
const CLOSE := 0.11
const THROW := 1.25  # a throw in VR feels weak without a little help
const FAR_OFF := 0.7  # metres from the hand, at which something that's stuck slips out of it
const LOUD := {"paper": 0.0, "note": 0.0, "map": 0.0, "card": 0.0, "wad": 4.0, "pen": 5.0, "key": 5.5, "slippers": 3.5, "stapler": 7.0, "trophy": 7.5, "mug": 8.0, "can": 8.0, "carton": 7.0}  # metres, at a good throw
const SOUNDS := {"paper": "paper", "note": "paper", "map": "paper", "wad": "wad", "pen": "tick", "key": "tick", "slippers": "thud", "stapler": "clatter", "trophy": "clatter", "mug": "clink", "can": "clatter", "carton": "thud"}

var level: Level
var building: Building
var guards: Array[Guard] = []
var hands: Array[Hand] = []
var carriers: Array[Carrier] = []
var keep := Callable()  # (thing) -> bool: it's let go of over the bag
var bodies := Bodies.new()

var _mesh := MeshInstance3D.new()
var _image: Image
var _places: ImageTexture
var _dirty := false
var _count := 0  # in the mesh
var _first: PackedFloat32Array = []  # how bright it was where each stood at first
var _blobs := MultiMeshInstance3D.new()
var _big: Array[Thing] = []
var _covered: Array[Thing] = []  # hidden under something
var _moving := {}  # thing -> true, those shown last frame that may since have come to rest


## The handle that a hand takes: it's put on whatever is nearest, just before.
class Carrier extends Grip:
	var thing: Thing
	var from := Transform3D()  # of a carton, as seen from the hand
	var want := Transform3D()  # where the hand has it
	var since := 0.0  # seconds in the hand
	var afar := false  # taken by pointing
	var leapt := false  # the player was moved, and this goes along
	var trail: Array = []  # [time, place, turn], for throwing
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
		c.on_far = func(hand: Hand) -> void:
			c.afar = true
			c.take(hand)
		c.glow = func(on: bool) -> void: _glow(c.thing, on)
		add_child(c)
		carriers.append(c)
	bodies.setup(level, guards, hands)
	bodies.struck.connect(_on_struck)
	bodies.hit.connect(func(t: Thing, whom: Guard, at: Vector3) -> void:
		heard.emit(t.place, LOUD.get(t.k, 4.0) * 0.6, SOUNDS.get(t.k, "tick"), -8.0)
		hit.emit(t, whom, at))
	bodies.lost.connect(func(t: Thing) -> void: lost.emit(t))
	add_child(bodies)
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
	var at := t.place
	var turned := t.turn
	var size := t.size
	if t.loose and t.spin.y.y < 0.98:  # it lies on its side, or stands on a corner
		var b := t.box_now()
		at = Vector3(b.get_center().x, b.position.y, b.get_center().z)
		size = b.size
		turned = 0.0
	var under: float = level.below(at + Vector3.UP * 0.05, t)[0] if t.loose else at.y
	var fade := clampf(1.0 - (at.y - under), 0.0, 1.0)
	var wide := 0.0 if t.gone else (1.16 if t.k != "chair" else 0.95) * fade
	_blobs.multimesh.set_instance_transform(i, Transform3D(Basis(Vector3.UP, turned) * Basis.from_scale(Vector3(size.x * wide + 0.001, 1, size.z * wide + 0.001)), Vector3(at.x, under + 0.004 + i % 5 * 0.0004, at.z)))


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
	bodies.add(t)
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
				bodies.hide_thing(t, true)
				_covered.append(t)
				if f.under == "sheet":  # so that it doesn't show through
					u.place.y += 0.005
					bodies.put(u)
					_write(u)


## Takes something out of the building, for good or into the bag.
func remove(t: Thing) -> void:
	for c in carriers:
		if c.thing == t and c.held_by:
			c.on_drop = Callable()
			c.drop()
			c.on_drop = _drop.bind(c)
			c.thing = null
	bodies.remove(t)
	_covered.erase(t)
	_moving.erase(t)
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
			if not t.gone and t.can_lift() and t.place.distance_squared_to(here) < 12.0:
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
	return not t.gone and t.held_by == null and t.can_lift() and not _is_covered(t)


func _is_covered(t: Thing) -> bool:
	return t.cover and not t.cover.gone and t.cover.held_by == null and t.cover.place.distance_to(t.place) < 0.13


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
	t.spin = t.pose().basis
	level.loosen(t)
	t.held_by = hand
	c.trail.clear()
	c.fresh = true
	c.since = 0.0
	c.want = t.pose()
	c.from = hand.aim.global_transform.affine_inverse() * c.want
	bodies.take(t, c.afar)
	c.afar = false
	_moving[t] = true
	if not t.is_big():
		heard.emit(t.place, 0.0, "paper" if t.k in ["paper", "note", "map"] else "tick", -14.0)
	if t.find.has("id") and not t.find.get("known", false):
		t.find.known = true
		found.emit(t)


func _hold(hand: Hand, delta: float, c: Carrier) -> void:
	var t := c.thing
	if t == null:
		return
	c.global_position = t.place
	c.since += delta
	if t.is_big():  # as it was taken
		_carry(c, t, hand.aim.global_transform * c.from, delta)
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
	_carry(c, t, Transform3D(turn.orthonormalized(), at), delta)


## The thing eases into the hand and then stays in it, unless something is in its way.
func _carry(c: Carrier, t: Thing, to: Transform3D, delta: float) -> void:
	var k := 1.0 if c.since > 0.3 or c.leapt else minf(delta * 25.0, 1.0)
	var before := c.want.origin
	c.want = Transform3D(Basis(c.want.basis.get_rotation_quaternion().slerp(to.basis.orthonormalized().get_rotation_quaternion(), k)), c.want.origin.lerp(to.origin, k))
	c.trail.append([_clock, c.want.origin, c.want.basis])
	if c.trail.size() > 7:
		c.trail.pop_front()
	if c.leapt:
		c.leapt = false
		c.trail.clear()
		t.spin = c.want.basis
		t.place = c.want.origin
		bodies.put(t)
	bodies.aim(t, c.want)
	var now := bodies.pose_of(t)
	var off := now.origin.distance_to(c.want.origin)
	if off > FAR_OFF and c.since > 0.6:
		c.drop()
		return
	# The body is a step behind the hand. Only when it's held back does that show.
	var behind := smoothstep(0.012, 0.05, off - before.distance_to(c.want.origin) * 2.0)
	t.spin = Basis(c.want.basis.get_rotation_quaternion().slerp(now.basis.get_rotation_quaternion(), behind))
	t.place = c.want.origin.lerp(now.origin, behind)
	if t.is_big():
		level.file_thing(t)
		_shade(t)
	_write(t)


## The player jumped or turned: what they hold comes along, instead of sweeping across the room.
func leap() -> void:
	for c in carriers:
		c.leapt = c.held_by != null


var _clock := 0.0
var _frame := 0
var _around: Array[Thing] = []  # what a hand could get to


func _crumple(t: Thing) -> void:
	heard.emit(t.place, 1.2, "crumple", -4.0)
	bodies.remove(t)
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
	bodies.add(t)
	bodies.take(t)
	_write(t)


func _drop(_hand: Hand, c: Carrier) -> void:
	var t := c.thing
	c.thing = null
	c.enabled = false
	if t == null or t.gone:
		return
	t.held_by = null
	if t.find.has("id") or keep.is_valid() and keep.call(t):
		bagged.emit(t)
		return
	var v := Vector3.ZERO
	var twist := Vector3.ZERO
	if c.trail.size() > 2:
		var first: Array = c.trail[0]
		var last: Array = c.trail[-1]
		var long := maxf(last[0] - first[0], 0.001)
		v = (last[1] - first[1]) / long
		var by := ((last[2] as Basis) * (first[2] as Basis).inverse()).get_rotation_quaternion()
		if by.w < 0.0:
			by = -by
		if by.get_angle() > 0.01:
			twist = by.get_axis() * by.get_angle() / long
	var eye: Vector3 = get_viewport().get_camera_3d().global_position if get_viewport().get_camera_3d() else t.place
	if not level.sees(eye, t.place, true) and eye.distance_to(t.place) < 2.0:  # not through a wall
		var stop := level.strike(eye, t.place)
		if not stop.is_empty():
			t.place = (stop[0] as Vector3).lerp(eye, 0.1)
			v = Vector3.ZERO
	if t.is_big():
		v *= 0.7
	elif v.length() > 0.6:
		v *= THROW
	throw(t, v, twist)


## Lets go of something at a speed, from where it is.
func throw(t: Thing, v: Vector3, twist := Vector3.ZERO) -> void:
	if not t.loose:
		t.spin = t.pose().basis
		level.loosen(t)
	bodies.put(t)
	bodies.let_go(t, v, twist.limit_length(20.0))
	_moving[t] = true


func _on_struck(t: Thing, speed: float) -> void:
	var share := clampf(speed / 4.5, 0.15, 1.2)
	var by_guard := t.held_by == null and guards.any(func(g: Guard) -> bool: return Vector2(g.position.x - t.place.x, g.position.z - t.place.z).length() < 0.6)
	heard.emit(t.place, 0.0 if by_guard else LOUD.get(t.k, 4.0) * share, SOUNDS.get(t.k, "tick"), linear_to_db(share) - 2.0)


# ------------------------------------------------------------------ every frame

func update(delta: float, _head: Vector3) -> void:
	_clock += delta
	for t: Thing in _covered.duplicate():
		if not _is_covered(t):
			_covered.erase(t)
			bodies.hide_thing(t, false)
	for t: Thing in bodies.moving():
		_moving[t] = true
	for t: Thing in _moving.keys():
		if not bodies.has(t):
			_moving.erase(t)
		elif t.held_by == null:
			_follow(t)
			if not bodies.is_moving(t):  # it has come to rest, and this was the last look
				_moving.erase(t)
	for t in level.stirred:  # by a guard's foot, with what lay on it
		bodies.put(t)
		_write(t)
		_shade(t)
	level.stirred.clear()
	if _dirty:
		_dirty = false
		_places.update(_image)


## Shows a thing where its body is. One that only settled a little stays as it was.
func _follow(t: Thing) -> void:
	var now := bodies.pose_of(t)
	if not t.loose:
		var was := t.pose()
		if now.origin.distance_to(was.origin) < 0.02 and now.basis.y.dot(was.basis.y) > 0.99 and now.basis.x.dot(was.basis.x) > 0.99:
			return
		level.loosen(t)
	t.spin = now.basis
	t.place = now.origin
	t.turn = atan2(now.basis.z.x, now.basis.z.z) if Vector2(now.basis.z.x, now.basis.z.z).length() > 0.1 else t.turn
	if t.is_big():
		level.file_thing(t)
		_shade(t)
	_write(t)
