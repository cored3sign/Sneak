class_name Lights
extends Node3D
## The light switches: one inside each room by the door, where the handle is, and one or
## two in every corridor. They turn off all the lamps there.

signal switched(zone: int, at: Vector3, on: bool, by_player: bool)

const HIGH := 1.15
const NEAR := 8.0

var level: Level
var building: Building
var switches: Array[Dictionary] = []  # { zone, node, rocker, button }

var _on := {}  # zone -> bool
var _t := 0.0


func setup(from: Level, rooms: Building) -> Lights:
	level = from
	building = rooms
	var zones: Array = level.data.get("zones", [])
	for z in zones.size():
		_on[z] = true
		if int(zones[z].lamps) == 0:
			continue
		var doors: Array = level.data.doors.filter(func(d: Dictionary) -> bool: return not d.get("id", "") in ["exit", "entry"] and d.axis == "x" and d.has("rooms"))
		if String(zones[z].id).begins_with("hall"):
			doors = doors.filter(func(d: Dictionary) -> bool: return building.zone_at(Vector2(d.x, d.z - _into(d) * 0.4)) == z)
			doors.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.x < b.x)
			for d: Dictionary in ([doors[0], doors[-1]] if doors.size() > 1 else doors):
				_put(z, d, -_into(d))
		else:
			for d: Dictionary in doors:
				if d.rooms[0] == zones[z].id:
					_put(z, d, _into(d))
					break
	return self


## Which way its room lies from a door.
func _into(d: Dictionary) -> float:
	for r: Dictionary in level.data.rooms:
		if r.id == d.rooms[0]:
			return signf(r.r[1] + r.r[3] / 2.0 - d.z)
	return 1.0


## Beside a door, on one side of the wall.
func _put(zone: int, d: Dictionary, out: float) -> void:
	var free: float = -level.hinges(d.id).side if d.has("id") else 1.0  # where the handle is
	var at := Vector3.ZERO
	for side: float in [free, -free]:
		at = Vector3(d.x + side * (d.w / 2.0 + 0.115), HIGH, d.z + out * 0.083)
		if level.strike(at + Vector3(0, 0, out * 0.3), at + Vector3(0, 0, out * 0.02)).is_empty() and not level.strike(at + Vector3(0, 0, out * 0.02), at - Vector3(0, 0, out * 0.1)).is_empty():
			break
	var node := Node3D.new()
	node.position = at
	node.rotation.y = 0.0 if out > 0.0 else PI
	add_child(node)
	Shapes.block(node, Vector3(0.075, 0.115, 0.008), Shapes.paint(Color(0.86, 0.85, 0.79), 0.2), Vector3.ZERO, 0.003)
	var rocker := Shapes.block(node, Vector3(0.036, 0.066, 0.012), Shapes.paint(Color(0.95, 0.94, 0.9), 0.3), Vector3(0, 0, 0.006))
	rocker.rotation.x = -0.16
	var b := RayButton.new().setup("", "", 0.075, false, 0.115)
	b.reach = Puzzles.REACH
	b.position.z = 0.016
	b.unseen()
	b.pressed.connect(func(_v: String) -> void: flip(zone, true, node.global_position))
	node.add_child(b)
	switches.append({"zone": zone, "node": node, "rocker": rocker, "button": b, "out": out})
	_light(switches[-1])


func _light(s: Dictionary) -> void:
	Models.light(s.node, building.light_at(s.node.position + Vector3(0, 0, s.out * 0.3)) * 0.9 + Vector3.ONE * 0.14)


func is_on(zone: int) -> bool:
	return _on.get(zone, true)


func flip(zone: int, by_player: bool, at: Vector3) -> void:
	_on[zone] = not _on[zone]
	building.dim(zone, 0.0 if _on[zone] else 1.0)
	for s in switches:
		if s.zone == zone:
			s.rocker.rotation.x = -0.16 if _on[zone] else 0.16
		_light(s)
	switched.emit(zone, at, _on[zone], by_player)


## The switch of a zone that's nearest to a place, or {}.
func nearest(zone: int, to: Vector3) -> Dictionary:
	var best := {}
	for s in switches:
		if s.zone == zone and (best.is_empty() or s.node.position.distance_to(to) < best.node.position.distance_to(to)):
			best = s
	return best


func update(delta: float, eye: Vector3) -> void:
	_t -= delta
	if _t > 0.0:
		return
	_t = 0.2
	for s in switches:
		s.node.visible = s.node.global_position.distance_to(eye) < NEAR
