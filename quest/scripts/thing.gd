class_name Thing
extends RefCounted
## Something that can be moved: where it is, how big, and what it stands on. See
## things.gd for what is done with it, and thing() in server/building/mesh.js for where
## it comes from. Its place is the middle of its underside.

enum Weight { SMALL, LIGHT, HEAVY }

const WEIGHTS := {
	"chair": Weight.LIGHT, "carton": Weight.LIGHT, "bin": Weight.LIGHT, "plant": Weight.LIGHT,
	"files": Weight.HEAVY, "cabinet": Weight.HEAVY, "cooler": Weight.HEAVY,
}
const SEAT := 0.47  # what's put on a chair lies this high, not on its back

var k := ""
var n := -1  # its place in the building's mesh, or -1 if it has a node of its own
var size := Vector3.ONE * 0.1
var weight := Weight.SMALL
var place := Vector3.ZERO
var turn := 0.0
var spin := Basis()  # while it tumbles or is held, instead of `turn`
var loose := false  # uses `spin`
var home := Vector3.ZERO
var on: Thing  # stands on this one, and goes where it goes
var riders: Array[Thing] = []
var held_by: Hand
var kicked := false  # by a guard
var soft := false  # the player is still in it, and may step out
var node: Node3D
var gone := false  # not in the building now
var find := {}  # what the mission says about it, if it was hidden
var cover: Thing  # lies on top of it, hiding it
var patches: Array[Vector2i] = []  # where the level has filed it
var marked := Rect2()  # the floor it keeps from guards


func setup(kind: String, box: Vector3, at: Vector3, turned := 0.0) -> Thing:
	k = kind
	size = box
	place = at
	home = at
	turn = turned
	weight = WEIGHTS.get(kind, Weight.SMALL)
	return self


func is_big() -> bool: return weight != Weight.SMALL
func is_heavy() -> bool: return weight == Weight.HEAVY
func top() -> float: return place.y + size.y


## Stands in the way of people, and of looks.
func blocks() -> bool:
	return is_big() and held_by == null and not gone


func flat() -> Vector2: return Vector2(place.x, place.z)
func half() -> Vector2: return Vector2(size.x, size.z) / 2.0
func pose() -> Transform3D: return Transform3D(spin if loose else Basis(Vector3.UP, turn), place)


## The rectangle around it, whichever way it's turned.
func bounds() -> Rect2:
	var h := half()
	var c := absf(cos(turn))
	var s := absf(sin(turn))
	var r := Vector2(h.x * c + h.y * s, h.x * s + h.y * c)
	return Rect2(flat() - r, r * 2.0)


## Pushes a round body out of it.
func push(p: Vector2, radius: float) -> Vector2:
	var q := (p - flat()).rotated(turn)
	var to := Level._push(q, Rect2(-half(), half() * 2.0), radius)
	return p if to == q else to.rotated(-turn) + flat()


## Its nearest point to another.
func near(p: Vector2) -> Vector2:
	return (p - flat()).rotated(turn).clamp(-half(), half()).rotated(-turn) + flat()


## Where a line from a to b meets it, with the way that side faces: [point, normal], or [].
func strike(a: Vector3, b: Vector3, high: float) -> Array:
	var inv := Basis(Vector3.UP, -turn)
	var box := AABB(Vector3(-size.x / 2.0, 0, -size.z / 2.0), Vector3(size.x, high, size.z))
	var from := inv * (a - place)
	if box.has_point(from):
		return []
	var hit: Variant = box.intersects_segment(from, inv * (b - place))
	return [] if hit == null else [inv.inverse() * (hit as Vector3) + place, inv.inverse() * side_of(box, hit)]


func crosses(a: Vector3, b: Vector3) -> bool:
	var inv := Basis(Vector3.UP, -turn)
	return AABB(Vector3(-size.x / 2.0, 0, -size.z / 2.0), size).intersects_segment(inv * (a - place), inv * (b - place)) != null


## The way out of the side of a box that a point lies on.
static func side_of(box: AABB, p: Vector3) -> Vector3:
	var best := Vector3.UP
	var least := INF
	for axis in 3:
		for way: float in [-1.0, 1.0]:
			var d := absf(p[axis] - (box.position[axis] if way < 0.0 else box.end[axis]))
			if d < least:
				least = d
				best = Vector3.ZERO
				best[axis] = way
	return best


## How deep two turned rectangles are in each other; 0 or less if they're apart.
static func overlap(c1: Vector2, h1: Vector2, t1: float, c2: Vector2, h2: Vector2, t2: float) -> float:
	var off := c2 - c1
	var x1 := Vector2.RIGHT.rotated(-t1)
	var x2 := Vector2.RIGHT.rotated(-t2)
	var y1 := x1.orthogonal()
	var y2 := x2.orthogonal()
	var least := INF
	for axis: Vector2 in [x1, y1, x2, y2]:
		var reach := h1.x * absf(axis.dot(x1)) + h1.y * absf(axis.dot(y1)) + h2.x * absf(axis.dot(x2)) + h2.y * absf(axis.dot(y2))
		least = minf(least, reach - absf(off.dot(axis)))
		if least <= 0.0:
			return least
	return least
