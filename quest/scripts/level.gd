class_name Level
extends RefCounted
## The building as facts: what blocks walking, what blocks sight, and how to get
## somewhere. It comes from the server with every mission (see server/building/floor.js).

const CELL := 0.25  # metres, for finding ways
const GUARD_ROOM := 0.3  # a guard's radius
const PATCH := 2.0  # metres; boxes are looked up by the patch of floor they stand on
const PLAIN := "way"  # what the ids of doors without a lock begin with
const PASS := 0.8  # radians; a door open this far lets people through
const WIDE := 1.6  # all the way, unless it can
const FLAT := 2.95  # lie against the wall
const HEAVY_SPEED := 0.35  # metres a second, for pushing a cabinet
const CLIMB := 1.5  # things starting above this don't block walking

var data := {}
var size := Vector2.ZERO
var height := 2.8
var number := 1  # of the floor
var stairs: Array[Stairs] = []
var things: Array[Thing] = []  # what can be moved
var stirred: Array[Thing] = []  # moved since things.gd last looked

var _solid: Array[Rect2] = []
var _boxes: Array[AABB] = []  # those of _solid
var _opaque: Array[AABB] = []
var _hard: Array[AABB] = []  # as _opaque, for things that fall on them
var _walls: Array[AABB] = []  # tall enough to stop a standing guard's view
var _doors := {}  # id -> see _hang()
var _grid := AStarGrid2D.new()
var _solid_at := {}  # patch -> which of _solid
var _opaque_at := {}
var _things_at := {}  # patch -> the big ones there


func _init(from := {}) -> void:
	if from.is_empty():
		return
	data = from
	size = Vector2(data.size[0], data.size[1])
	height = data.height
	number = int(data.get("number", 1))
	var wells: Dictionary = data.get("stairs", {})
	if wells.has("down"):
		stairs.append(Stairs.new("exit", wells.down))
	if wells.has("up"):
		stairs.append(Stairs.new("entry", wells.up))
	for t: Dictionary in data.get("things", []):
		var size_of := Vector3(t.size[0], t.size[1], t.size[2])
		things.append(Thing.new().setup(t.k, size_of, to_place(t.at), t.turn))
		things[-1].n = things.size() - 1
	for b: Dictionary in data.boxes:
		if b.get("move", false) and not things.is_empty():
			continue
		var box := to_box(b.b)
		if b.get("solid", false) and box.position.y < CLIMB:
			_file(_solid_at, _flat(box).grow(0.6), _solid.size())
			_solid.append(_flat(box))
			_boxes.append(box)
		if b.get("solid", false) or b.k in ["lintel", "panel"]:
			_file(_opaque_at, _flat(box), _opaque.size())
			_opaque.append(box)
			_hard.append(AABB(box.position, Vector3(box.size.x, 0.45, box.size.z)) if b.k == "sofa" else box)
			if box.end.y > 1.6:
				_walls.append(box)
	# Ordinary rooms have doors too, which stand open at first. The server doesn't name them.
	for i in data.doors.size():
		var d: Dictionary = data.doors[i]
		if not d.has("id") and d.axis == "x" and d.w < 1.3 and d.has("rooms"):
			d.id = "%s%d" % [PLAIN, i]
	_grid.region = Rect2i(0, 0, int(size.x / CELL) + 1, int(size.y / CELL) + 1)
	_grid.cell_size = Vector2(CELL, CELL)
	_grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_grid.update()
	for r in _solid:
		_block(r, true)
	for t in things:
		if t.is_big():
			_file_thing(t)
			if t.is_heavy():
				t.marked = t.bounds()
				_block(t.marked, true)
	_stack()
	for d: Dictionary in data.doors:
		if is_plain(d.get("id", "")):
			set_door(d.id, false)


static func is_plain(id: String) -> bool:
	return id.begins_with(PLAIN)


static func _patches(r: Rect2) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var from := Vector2i((r.position / PATCH).floor())
	var to := Vector2i((r.end / PATCH).floor())
	for i in range(from.x, to.x + 1):
		for j in range(from.y, to.y + 1):
			out.append(Vector2i(i, j))
	return out


static func _file(into: Dictionary, r: Rect2, which: int) -> void:
	for c in _patches(r):
		if not into.has(c):
			into[c] = PackedInt32Array()
		into[c].append(which)


func door(id: String) -> Dictionary:
	for d: Dictionary in data.get("doors", []):
		if d.get("id", "") == id:
			return d
	return {}


static func to_box(b: Array) -> AABB:
	var from := Vector3(b[0], b[1], b[2])
	return AABB(from, Vector3(b[3], b[4], b[5]) - from)


static func to_place(at: Array) -> Vector3:
	return Vector3(at[0], at[1], at[2])


static func _flat(box: AABB) -> Rect2:
	return Rect2(box.position.x, box.position.z, box.size.x, box.size.z)


## Wide enough open to walk through.
func is_open(which: String) -> bool:
	return not _doors.has(which) or _doors[which].angle >= PASS


func is_locked(which: String) -> bool:
	return _doors.has(which) and _doors[which].locked


## The stairs behind a door, or null.
func stairs_at(which: String) -> Stairs:
	for s in stairs:
		if s.door == which:
			return s
	return null


## Shuts and locks a door, or unlocks it and opens it wide.
func set_door(which: String, closed: bool) -> void:
	if not _doors.has(which):
		_doors[which] = _hang(door(which))
	_doors[which].locked = closed
	swing(which, 0.0 if closed else _doors[which].wide)
	_mark(which)


## Unlocks a door that stays as it is.
func unlock(which: String) -> void:
	if _doors.has(which):
		_doors[which].locked = false
		_mark(which)


## Turns a door on its hinges; 0 is shut.
func swing(which: String, angle: float) -> void:
	var d: Dictionary = _doors[which]
	d.angle = angle
	d.end = d.hinge + (d.along as Vector2).rotated(-angle * d.way) * d.w


## A door that moves never shoves the player, which would be sickening: it goes past them,
## and only stops them again once they're clear of it.
func soften(which: String) -> void:
	_doors[which].soft = true


func settle(which: String, p: Vector2, radius: float) -> void:
	var d: Dictionary = _doors[which]
	if d.soft and (_push(p, d.rect, radius) if d.angle < PASS else _push_off(p, d.hinge, d.end, radius)) == p:
		d.soft = false


## { hinge, along: from the hinge when shut, way: 1 or -1 around y, w, into: the room's side }
func hinges(which: String) -> Dictionary:
	return _doors[which] if _doors.has(which) else _hang(door(which))


## A door swings into its room, away from whatever opens it; the exit to the street
## swings outwards.
func _hang(d: Dictionary) -> Dictionary:
	var side := 1.0  # where the hinges are
	var into := 1.0
	for r: Dictionary in data.get("rooms", []):
		if r.id == d.get("rooms", [""])[0]:
			into = signf(r.r[1] + r.r[3] / 2.0 - d.z)
			side = -1.0 if d.x - r.r[0] < r.r[0] + r.r[2] - d.x else 1.0
	if d.get("id", "") == "exit" and stairs_at("exit") == null:
		into = -into
	for g: Dictionary in data.get("gadgets", []):
		if g.get("door", "") == d.get("id", "-") and g.type in ["keypad", "reader", "lamp"]:
			side = -signf(g.at[0] - d.x)
	# Folded back against the wall if nothing is in the way, on either side if that's free to choose.
	var wide := WIDE
	var sides := [side, -side] if is_plain(d.get("id", "")) else [side]
	for angle: float in [FLAT, WIDE]:
		var fits := sides.filter(func(s: float) -> bool: return _leaf_fits(d, s, into, angle))
		if not fits.is_empty():
			side = fits[0]
			wide = angle
			break
	var box := AABB(Vector3(d.x - d.w / 2.0, 0, d.z - 0.05), Vector3(d.w, data.doorHeight, 0.1))
	return {
		"rect": _flat(box), "box": box, "hinge": Vector2(d.x + side * d.w / 2.0, d.z), "along": Vector2(-side, 0), "w": float(d.w),
		"way": into * side, "into": into, "side": side, "wide": wide, "angle": 0.0, "end": Vector2(d.x - side * d.w / 2.0, d.z), "locked": false,
		"soft": false,  # moving, see soften()
	}


## Is there room for a door to swing this far? Only the end of it counts, as the hinge is at the wall.
func _leaf_fits(d: Dictionary, side: float, into: float, angle: float) -> bool:
	var hinge := Vector2(d.x + side * d.w / 2.0, d.z)
	for k: float in [0.5, 0.75, 1.0]:
		for a: float in [angle, angle * 0.75, angle * 0.5]:
			var p: Vector2 = hinge + Vector2(-side, 0).rotated(-a * into * side) * d.w * k
			for r in _solid:
				if r.grow(0.015).has_point(p):
					return false
			for t in things:
				if t.is_heavy() and t.push(p, 0.015) != p:
					return false
	return true


## Guards can open what isn't locked.
func _mark(which: String) -> void:
	_mark_again(_doors[which].rect)


## A shut door on the straight line from a to b that a guard has to open, or "".
func shut_door_between(a: Vector2, b: Vector2) -> String:
	for id: String in _doors:
		var d: Dictionary = _doors[id]
		if d.angle < PASS and not d.locked and d.box.grow(0.05).intersects_segment(Vector3(a.x, 1, a.y), Vector3(b.x, 1, b.y)):
			return id
	return ""


func _block(r: Rect2, on: bool) -> void:
	var g := r.grow(GUARD_ROOM)
	var from := Vector2i((g.position / CELL).ceil()).clamp(Vector2i.ZERO, _grid.region.size - Vector2i.ONE)
	var to := Vector2i((g.end / CELL).floor()).clamp(Vector2i.ZERO, _grid.region.size - Vector2i.ONE)
	for i in range(from.x, to.x + 1):
		for j in range(from.y, to.y + 1):
			_grid.set_point_solid(Vector2i(i, j), on)


## Works out anew where guards can walk, around some part of the floor.
func _mark_again(area: Rect2) -> void:
	var g := area.grow(GUARD_ROOM)
	var from := Vector2i((g.position / CELL).ceil()).clamp(Vector2i.ZERO, _grid.region.size - Vector2i.ONE)
	var to := Vector2i((g.end / CELL).floor()).clamp(Vector2i.ZERO, _grid.region.size - Vector2i.ONE)
	for i in range(from.x, to.x + 1):
		for j in range(from.y, to.y + 1):
			_grid.set_point_solid(Vector2i(i, j), _in_the_way(Vector2(i, j) * CELL))


func _in_the_way(p: Vector2) -> bool:
	var c := Vector2i((p / PATCH).floor())
	for i: int in _solid_at.get(c, PackedInt32Array()):
		if _solid[i].grow(GUARD_ROOM).has_point(p):
			return true
	for t: Thing in _things_at.get(c, []):
		if t.is_heavy() and t.blocks() and t.place.y < 0.05 and t.bounds().grow(GUARD_ROOM).has_point(p):
			return true
	for d: Dictionary in _doors.values():
		if d.locked and d.rect.grow(GUARD_ROOM).has_point(p):
			return true
	return false


# ------------------------------------------------------------------ things that move

func _file_thing(t: Thing) -> void:
	for c in t.patches:
		_things_at[c].erase(t)
	t.patches.clear()
	if t.gone:
		return
	t.patches = _patches(t.bounds().grow(0.6))
	for c in t.patches:
		if not _things_at.has(c):
			_things_at[c] = []
		_things_at[c].append(t)


## Finds out what stands on what, at the start.
func _stack() -> void:
	for t in things:
		if t.place.y < 0.05:
			continue
		for u: Thing in _things_at.get(Vector2i((t.flat() / PATCH).floor()), []):
			if u != t and absf(u.top() - t.place.y) < 0.02 and u.push(t.flat(), 0.001) != t.flat():
				_put_on(t, u)
				break


func _put_on(t: Thing, u: Thing) -> void:
	if t.on:
		t.on.riders.erase(t)
	t.on = u
	if u:
		u.riders.append(t)


## Adds something that wasn't in the building, or takes it out again.
func add_thing(t: Thing) -> void:
	things.append(t)


func remove_thing(t: Thing) -> void:
	_put_on(t, null)
	t.gone = true
	_file_thing(t)
	if t.is_heavy():
		_mark_again(t.marked)


## How deep a big thing would be in a wall, a desk, a shut door or another big thing.
func depth_of(t: Thing, at: Vector3, turned: float) -> float:
	var most := 0.0
	var c := Vector2(at.x, at.z)
	var h := t.half()
	for q in _patches(Rect2(c, Vector2.ZERO).grow(h.length())):
		for i: int in _solid_at.get(q, PackedInt32Array()):
			var b := _boxes[i]
			if b.position.y < at.y + t.size.y and b.end.y > at.y + 0.02:
				most = maxf(most, Thing.overlap(c, h, turned, _solid[i].get_center(), _solid[i].size / 2.0, 0.0))
		for u: Thing in _things_at.get(q, []):
			if u != t and u.on != t and t.on != u and u.blocks() and u.place.y < at.y + t.size.y and u.top() > at.y + 0.02:
				most = maxf(most, Thing.overlap(c, h, turned, u.flat(), u.half(), u.turn))
	for id: String in _doors:
		var d: Dictionary = _doors[id]
		if d.angle < PASS or id in ["exit", "entry"]:
			most = maxf(most, Thing.overlap(c, h, turned, d.rect.get_center(), d.rect.size / 2.0, 0.0))
	return most


## Moves something with all that stands on it, if there's room. True if it moved.
func shift(t: Thing, at: Vector3, turned: float) -> bool:
	if t.is_big() and depth_of(t, at, turned) > maxf(0.004, depth_of(t, t.place, t.turn) + 0.0005):
		return false
	place_thing(t, at, turned)
	return true


func place_thing(t: Thing, at: Vector3, turned: float) -> void:
	var by := angle_difference(t.turn, turned)
	var from := t.place
	t.place = at
	t.turn = turned
	if t.is_big():
		_file_thing(t)
	if not t in stirred:
		stirred.append(t)
	for r in t.riders:
		place_thing(r, at + (r.place - from).rotated(Vector3.UP, by), r.turn + by)


## Someone walks against the furniture. Light things go along, heavy ones slowly.
## Guards mind neither what they kick aside nor the noise of it.
func shove(p: Vector2, radius: float, delta: float, by_guard := false) -> void:
	for t: Thing in _things_at.get(Vector2i((p / PATCH).floor()), []).duplicate():
		if not t.blocks() or t.soft or t.on or t.place.y > 0.05:
			continue
		var out := t.push(p, radius)
		if out == p:
			continue
		var by := p - out
		if by_guard and t.is_heavy():
			continue
		t.kicked = by_guard
		nudge(t, by.limit_length(HEAVY_SPEED * delta) if t.is_heavy() else by, t.near(p))
		if by_guard:
			t.home = t.place


## Pushes something at a point, which also turns it. It slides along what's in its way.
func nudge(t: Thing, by: Vector2, at: Vector2) -> bool:
	var arm := at - t.flat()
	var twist := clampf(arm.cross(by) / (arm.length_squared() + 0.06), -0.2, 0.2)
	for way: Array in [[by, twist], [by, 0.0], [Vector2(by.x, 0), 0.0], [Vector2(0, by.y), 0.0]]:
		if way[0].length() > 0.0002 and shift(t, t.place + Vector3(way[0].x, 0, way[0].y), t.turn - way[1]):
			return true
	return false


## Something heavy came to rest, so guards have to walk round it.
func rest_thing(t: Thing) -> void:
	if t.is_heavy():
		_mark_again(t.marked)
		t.marked = t.bounds()
		_mark_again(t.marked)


## Lets the player step out of what was put down on them.
func settle_things(p: Vector2, radius: float) -> void:
	for t: Thing in _things_at.get(Vector2i((p / PATCH).floor()), []):
		if t.soft and t.push(p, radius) == p:
			t.soft = false


## Something heavy on the way that a guard has to go round.
func heavy_ahead(p: Vector2, dir: Vector2) -> bool:
	var to := p + dir * 0.35
	for t: Thing in _things_at.get(Vector2i((to / PATCH).floor()), []):
		if t.is_heavy() and t.blocks() and t.place.y < 0.05 and t.push(to, 0.2) != to:
			return true
	return false


## What's under a spot: [height, the thing or null].
func below(at: Vector3, skip: Thing = null) -> Array:
	var best := [0.0, null]
	var p := Vector2(at.x, at.z)
	var c := Vector2i((p / PATCH).floor())
	for i: int in _opaque_at.get(c, PackedInt32Array()):
		var b := _hard[i]
		if b.end.y <= at.y + 0.03 and b.end.y > best[0] and p.x > b.position.x and p.x < b.end.x and p.y > b.position.z and p.y < b.end.z:
			best = [b.end.y, null]
	for t: Thing in _things_at.get(c, []):
		var high := t.place.y + (Thing.SEAT if t.k == "chair" else t.size.y)
		if t != skip and t.on != skip and t.blocks() and high <= at.y + 0.03 and high > best[0] and t.push(p, 0.001) != p:
			best = [high, t]
	return best


## The first thing that something flying from a to b hits: [point, normal, thing or null], or [].
func strike(a: Vector3, b: Vector3) -> Array:
	var best := []
	var near := INF
	for c in _patches(Rect2(a.x, a.z, 0, 0).expand(Vector2(b.x, b.z))):
		for i: int in _opaque_at.get(c, PackedInt32Array()):
			if _hard[i].has_point(a):
				continue
			var hit: Variant = _hard[i].intersects_segment(a, b)
			if hit != null and a.distance_to(hit) < near:
				near = a.distance_to(hit)
				best = [hit, Thing.side_of(_hard[i], hit), null]
		for t: Thing in _things_at.get(c, []):
			var hit := t.strike(a, b, Thing.SEAT if t.k == "chair" else t.size.y) if t.blocks() else []
			if not hit.is_empty() and a.distance_to(hit[0]) < near:
				near = a.distance_to(hit[0])
				best = [hit[0], hit[1], t]
	for d: Dictionary in _doors.values():
		var hit: Variant = null
		var normal := Vector3(0, 0, signf(a.z - d.hinge.y))
		if d.angle < 0.05:
			hit = d.box.intersects_segment(a, b)
		else:
			var at: Variant = Geometry2D.segment_intersects_segment(Vector2(a.x, a.z), Vector2(b.x, b.z), d.hinge, d.end)
			if at != null:
				var y := lerpf(a.y, b.y, Vector2(a.x, a.z).distance_to(at) / maxf(Vector2(a.x, a.z).distance_to(Vector2(b.x, b.z)), 0.001))
				if y < data.doorHeight:
					hit = Vector3(at.x, y, at.y)
					var n: Vector2 = (d.end - d.hinge).orthogonal().normalized()
					normal = Vector3(n.x, 0, n.y) * signf(n.dot(Vector2(a.x, a.z) - at))
		if hit != null and a.distance_to(hit) < near:
			near = a.distance_to(hit)
			best = [hit, normal, null]
	for y: float in [0.0, height]:
		if (a.y - y) * (b.y - y) < 0.0 or b.y == y:
			var at := a.lerp(b, (a.y - y) / (a.y - b.y)) if a.y != b.y else b
			if a.distance_to(at) < near:
				near = a.distance_to(at)
				best = [at, Vector3.UP if y == 0.0 else Vector3.DOWN, null]
	return best


# ------------------------------------------------------------------ walking and looking

## Pushes a round body out of walls and furniture. Someone who lands from a jump kicks
## light things aside, so those don't count then.
func slide(p: Vector2, radius: float, light := true) -> Vector2:
	for again in 3:
		var moved := false
		for i: int in _solid_at.get(Vector2i((p / PATCH).floor()), PackedInt32Array()):
			var q := _push(p, _solid[i], radius)
			moved = moved or q != p
			p = q
		for t: Thing in _things_at.get(Vector2i((p / PATCH).floor()), []):
			if t.soft or not t.blocks() or t.place.y >= CLIMB or not (light or t.is_heavy()):
				continue
			var q := t.push(p, radius)
			moved = moved or q != p
			p = q
		for d: Dictionary in _doors.values():
			if d.soft:
				continue
			var q := _push(p, d.rect, radius) if d.angle < PASS else _push_off(p, d.hinge, d.end, radius)
			moved = moved or q != p
			p = q
		if not moved:
			break
	return p


## The edge of an open door.
static func _push_off(p: Vector2, a: Vector2, b: Vector2, radius: float) -> Vector2:
	var near := Geometry2D.get_closest_point_to_segment(p, a, b)
	var d := p.distance_to(near)
	return p if d >= radius or d < 0.0001 else near + (p - near) / d * (radius + 0.0005)


static func _push(p: Vector2, r: Rect2, radius: float) -> Vector2:
	var near := p.clamp(r.position, r.end)
	var off := p - near
	var d := off.length()
	if d >= radius:
		return p
	if d > 0.0001:
		return near + off / d * (radius + 0.0005)
	# Inside it: out through the nearest side.
	var sides := [p.x - r.position.x, r.end.x - p.x, p.y - r.position.y, r.end.y - p.y]
	match sides.find(sides.min()):
		0: return Vector2(r.position.x - radius, p.y)
		1: return Vector2(r.end.x + radius, p.y)
		2: return Vector2(p.x, r.position.y - radius)
		_: return Vector2(p.x, r.end.y + radius)


## True if a body can walk straight from a to b.
func clear_way(a: Vector2, b: Vector2) -> bool:
	var from := Vector3(a.x, 0.5, a.y)
	var to := Vector3(b.x, 0.5, b.y)
	for r in _solid:
		var g := r.grow(GUARD_ROOM - 0.02)
		if AABB(Vector3(g.position.x, 0, g.position.y), Vector3(g.size.x, 1, g.size.y)).intersects_segment(from, to):
			return false
	for t in things:
		if t.is_heavy() and t.blocks() and t.place.y < 0.05:
			var g := t.bounds().grow(GUARD_ROOM - 0.02)
			if AABB(Vector3(g.position.x, 0, g.position.y), Vector3(g.size.x, 1, g.size.y)).intersects_segment(from, to):
				return false
	for d: Dictionary in _doors.values():
		if d.locked and d.box.grow(GUARD_ROOM).intersects_segment(from, to):
			return false
	return true


## `past` looks past furniture that can be moved.
func sees(from: Vector3, to: Vector3, past := false) -> bool:
	var area := Rect2(from.x, from.z, 0, 0).expand(Vector2(to.x, to.z))
	for c in _patches(area):
		for i: int in _opaque_at.get(c, PackedInt32Array()):
			if _opaque[i].intersects_segment(from, to):
				return false
		if not past:
			for t: Thing in _things_at.get(c, []):
				if t.blocks() and t.crosses(from, to):
					return false
	for d: Dictionary in _doors.values():
		if _hides(d, from, to):
			return false
	return true


## Is the door itself in between, however far open it is?
func _hides(d: Dictionary, from: Vector3, to: Vector3) -> bool:
	if d.angle < 0.05:
		return d.box.intersects_segment(from, to) != null
	var a := Vector2(from.x, from.z)
	var b := Vector2(to.x, to.z)
	var at: Variant = Geometry2D.segment_intersects_segment(a, b, d.hinge, d.end)
	return at != null and lerpf(from.y, to.y, a.distance_to(at) / maxf(a.distance_to(b), 0.001)) < data.doorHeight


## Where a jump from a towards b ends: at b, or short of whatever stands in between
## that's higher than a desk, and never inside something. Things that can be moved don't
## stop it.
func land(a: Vector2, b: Vector2, radius: float) -> Vector2:
	var from := Vector3(a.x, 1.0, a.y)
	var to := Vector3(b.x, 1.0, b.y)
	var way := _opaque.duplicate()
	for d: Dictionary in _doors.values():
		if d.angle < PASS:
			way.append(d.box)
	for box: AABB in way:
		var hit: Variant = box.intersects_segment(from, to)
		if hit != null:
			to = hit
	for d: Dictionary in _doors.values():
		if d.angle >= PASS:
			var at: Variant = Geometry2D.segment_intersects_segment(a, Vector2(to.x, to.z), d.hinge, d.end)
			if at != null:
				to = Vector3(at.x, 1.0, at.y)
	var end := Vector2(to.x, to.z)
	if end != b:
		end = a + (end - a).limit_length(maxf(end.distance_to(a) - radius, 0.0))
	end = slide(end, radius, false)
	return end if slide(end, radius, false).distance_to(end) < 0.02 and sees(from, Vector3(end.x, 1.0, end.y), true) else a


## The walls near a spot, for look_along().
func walls_near(at: Vector3, reach: float) -> Array[AABB]:
	var area := AABB(at - Vector3(reach, 5, reach), Vector3(reach * 2, 10, reach * 2))
	var out: Array[AABB] = []
	for w in _walls:
		if area.intersects(w):
			out.append(w)
	for t in things:
		if t.is_big() and t.top() > 1.6 and t.blocks():
			var b := t.bounds()
			var box := AABB(Vector3(b.position.x, 0, b.position.y), Vector3(b.size.x, t.top(), b.size.y))
			if area.intersects(box):
				out.append(box)
	for d: Dictionary in _doors.values():
		if d.angle < 0.05:
			out.append(d.box)
	return out


## Doors that stand open near a spot, as [hinge, end], for look_along().
func leaves_near(at: Vector3, reach: float) -> Array:
	var out := []
	for d: Dictionary in _doors.values():
		if d.angle >= 0.05 and d.hinge.distance_to(Vector2(at.x, at.z)) < reach + d.w:
			out.append([d.hinge, d.end])
	return out


## How far one can look along a line before a wall.
static func look_along(walls: Array[AABB], from: Vector3, dir: Vector3, reach: float, leaves := []) -> float:
	var to := from + dir * reach
	for w in walls:
		var hit: Variant = w.intersects_segment(from, to)
		if hit != null:
			to = hit
	for l: Array in leaves:
		var at: Variant = Geometry2D.segment_intersects_segment(Vector2(from.x, from.z), Vector2(to.x, to.z), l[0], l[1])
		if at != null:
			to = Vector3(at.x, from.y, at.y)
	return from.distance_to(to)


## The corners to walk past to get from a to b, or nothing if there's no way.
func way(a: Vector2, b: Vector2) -> PackedVector2Array:
	var from := _open_cell(a)
	var to := _open_cell(b)
	if from.x < 0 or to.x < 0:
		return PackedVector2Array()
	var steps := _grid.get_point_path(from, to)
	if steps.is_empty():
		return steps
	# Straighten it: skip every corner that can be cut.
	var out := PackedVector2Array()
	var at := a
	var i := 0
	while i < steps.size() - 1:
		var next := i + 1
		for j in range(steps.size() - 1, i + 1, -1):
			if clear_way(at, steps[j]):
				next = j
				break
		at = steps[next]
		out.append(at)
		i = next
	if out.is_empty():
		out.append(steps[-1])
	return out


func _open_cell(p: Vector2) -> Vector2i:
	var c := Vector2i((p / CELL).round())
	for ring in 9:
		for i in range(-ring, ring + 1):
			for j in range(-ring, ring + 1):
				var q := c + Vector2i(i, j)
				if maxi(absi(i), absi(j)) == ring and _grid.region.has_point(q) and not _grid.is_point_solid(q):
					return q
	return Vector2i(-1, -1)


## Some place that guards may go to: a corridor, or a room.
func somewhere() -> Vector2:
	var spots: Array = data.get("halls", []) + data.get("rooms", []).map(func(r: Dictionary) -> Array: return r.r)
	if spots.is_empty():
		return Vector2.INF
	for again in 8:
		var r: Array = spots[randi() % spots.size()]
		var p := Vector2(r[0] + r[2] * randf_range(0.15, 0.85), r[1] + r[3] * randf_range(0.25, 0.75))
		if not _in_the_way(p):
			return p
	return Vector2.INF


## The number of the room at a spot, or "" in a corridor.
func room_at(p: Vector2) -> String:
	for r: Dictionary in data.get("rooms", []):
		if Rect2(r.r[0], r.r[1], r.r[2], r.r[3]).has_point(p):
			return r.id
	return ""
