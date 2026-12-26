class_name Level
extends RefCounted
## The building as facts: what blocks walking, what blocks sight, and how to get
## somewhere. It comes from the server with every mission (see server/building/floor.js).

const CELL := 0.25  # metres, for finding ways
const GUARD_ROOM := 0.3  # a guard's radius
const PATCH := 2.0  # metres; boxes are looked up by the patch of floor they stand on
const CLIMB := 1.5  # things starting above this don't block walking

var data := {}
var size := Vector2.ZERO
var height := 2.8
var number := 1  # of the floor
var stairs: Array[Stairs] = []

var _solid: Array[Rect2] = []
var _opaque: Array[AABB] = []
var _walls: Array[AABB] = []  # tall enough to stop a standing guard's view
var _doors := {}  # id -> { rect, box }, only while closed
var _grid := AStarGrid2D.new()
var _solid_at := {}  # patch -> which of _solid
var _opaque_at := {}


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
	for b: Dictionary in data.boxes:
		var box := to_box(b.b)
		if b.get("solid", false) and box.position.y < CLIMB:
			_file(_solid_at, _flat(box).grow(0.6), _solid.size())
			_solid.append(_flat(box))
		if b.get("solid", false) or b.k in ["lintel", "panel"]:
			_file(_opaque_at, _flat(box), _opaque.size())
			_opaque.append(box)
			if box.end.y > 1.6:
				_walls.append(box)
	_grid.region = Rect2i(0, 0, int(size.x / CELL) + 1, int(size.y / CELL) + 1)
	_grid.cell_size = Vector2(CELL, CELL)
	_grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_grid.update()
	for r in _solid:
		_block(r, true)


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


func is_open(which: String) -> bool:
	return not _doors.has(which)


## The stairs behind a door, or null.
func stairs_at(which: String) -> Stairs:
	for s in stairs:
		if s.door == which:
			return s
	return null


func set_door(which: String, closed: bool) -> void:
	if closed == _doors.has(which):
		return
	if closed:
		var d := door(which)
		var box := AABB(Vector3(d.x - d.w / 2.0, 0, d.z - 0.05), Vector3(d.w, data.doorHeight, 0.1))
		_doors[which] = {"rect": _flat(box), "box": box}
		_block(_doors[which].rect, true)
	else:
		_block(_doors[which].rect, false)
		_doors.erase(which)
		for r in _solid:  # the door frame is still there
			_block(r, true)


func _block(r: Rect2, on: bool) -> void:
	var g := r.grow(GUARD_ROOM)
	var from := Vector2i((g.position / CELL).ceil()).clamp(Vector2i.ZERO, _grid.region.size - Vector2i.ONE)
	var to := Vector2i((g.end / CELL).floor()).clamp(Vector2i.ZERO, _grid.region.size - Vector2i.ONE)
	for i in range(from.x, to.x + 1):
		for j in range(from.y, to.y + 1):
			_grid.set_point_solid(Vector2i(i, j), on)


## Pushes a round body out of walls and furniture.
func slide(p: Vector2, radius: float) -> Vector2:
	for again in 3:
		var moved := false
		for i: int in _solid_at.get(Vector2i((p / PATCH).floor()), PackedInt32Array()):
			var q := _push(p, _solid[i], radius)
			moved = moved or q != p
			p = q
		for d: Dictionary in _doors.values():
			var q := _push(p, d.rect, radius)
			moved = moved or q != p
			p = q
		if not moved:
			break
	return p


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
	for d: Dictionary in _doors.values():
		if d.box.grow(GUARD_ROOM).intersects_segment(from, to):
			return false
	return true


func sees(from: Vector3, to: Vector3) -> bool:
	var area := Rect2(from.x, from.z, 0, 0).expand(Vector2(to.x, to.z))
	for c in _patches(area):
		for i: int in _opaque_at.get(c, PackedInt32Array()):
			if _opaque[i].intersects_segment(from, to):
				return false
	for d: Dictionary in _doors.values():
		if d.box.intersects_segment(from, to):
			return false
	return true


## Where a jump from a towards b ends: at b, or short of whatever stands in between
## that's higher than a desk, and never inside something.
func land(a: Vector2, b: Vector2, radius: float) -> Vector2:
	var from := Vector3(a.x, 1.0, a.y)
	var to := Vector3(b.x, 1.0, b.y)
	var way := _opaque.duplicate()
	for d: Dictionary in _doors.values():
		way.append(d.box)
	for box: AABB in way:
		var hit: Variant = box.intersects_segment(from, to)
		if hit != null:
			to = hit
	var end := Vector2(to.x, to.z)
	if end != b:
		end = a + (end - a).limit_length(maxf(end.distance_to(a) - radius, 0.0))
	end = slide(end, radius)
	return end if slide(end, radius).distance_to(end) < 0.02 and sees(from, Vector3(end.x, 1.0, end.y)) else a


## The walls near a spot, for look_along().
func walls_near(at: Vector3, reach: float) -> Array[AABB]:
	var area := AABB(at - Vector3(reach, 5, reach), Vector3(reach * 2, 10, reach * 2))
	var out: Array[AABB] = []
	for w in _walls:
		if area.intersects(w):
			out.append(w)
	for d: Dictionary in _doors.values():
		out.append(d.box)
	return out


## How far one can look along a line before a wall.
static func look_along(walls: Array[AABB], from: Vector3, dir: Vector3, reach: float) -> float:
	var to := from + dir * reach
	for w in walls:
		var hit: Variant = w.intersects_segment(from, to)
		if hit != null:
			to = hit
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


## The number of the room at a spot, or "" in a corridor.
func room_at(p: Vector2) -> String:
	for r: Dictionary in data.get("rooms", []):
		if Rect2(r.r[0], r.r[1], r.r[2], r.r[3]).has_point(p):
			return r.id
	return ""
