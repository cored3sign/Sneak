class_name Stairs
extends RefCounted
## Where one can stand in a stairwell. See server/building/stairs.js for its shape and
## its own space: u across, v out from the middle of the wall with the doors.
## The floor in view is always at height 0, so stairs down go below it, and stairs from
## the floor above come from over it.

const RISE := 3.3
const LAND := 1.5
const RUN := 2.45
const MID := 1.25
const HALF := 1.3
const DOOR := 1.05
const BODY := 0.25
const STEP := 0.45  # metres up or down that one can go at once

var door := ""  # "exit" for stairs down, "entry" for those from above
var at := Vector2.ZERO
var way := 1.0  # -1 where out is north
var top := 0.0  # height of the upper landing


func _init(which: String, plan: Dictionary) -> void:
	door = which
	at = Vector2(plan.x, plan.z)
	way = -1.0 if plan.out == "n" else 1.0
	top = 0.0 if which == "exit" else RISE


func local(p: Vector2) -> Vector2: return (p - at) * way
func world(q: Vector2) -> Vector2: return at + q * way


func covers(p: Vector2) -> bool:
	var q := local(p)
	return q.y > 0.05 and q.y < LAND + RUN + MID and absf(q.x) < HALF


func _height(which: int, v: float) -> float:
	var t := clampf((v - LAND) / RUN, 0.0, 1.0) * RISE / 2.0
	match which:
		0: return top
		1: return top - t
		2: return top - RISE / 2.0
		3: return top - RISE + t
		4: return top - RISE
		_: return 0.0


## The nearest place to stand: x and z, and the height in y. Heights far from the one
## the player is at belong to another turn of the stairs.
func stand(p: Vector2, ground: float, door_open: bool) -> Vector3:
	var q := local(p)
	var side := HALF - BODY
	var parts := [
		Rect2(-side, 0.08 + BODY, side * 2, LAND - 0.12 - BODY - 0.08),
		Rect2(-side, LAND - 0.25, side - 0.08 - BODY, RUN + 0.3),
		Rect2(-side, LAND + RUN, side * 2, MID - BODY),
		Rect2(0.08 + BODY, LAND - 0.25, side - 0.08 - BODY, RUN + 0.3),
		Rect2(-side, 0.08 + BODY, side * 2, LAND - 0.12 - BODY - 0.08),
	]
	if door_open:
		var w := DOOR / 2.0 - 0.2
		parts.append(Rect2(-w, -0.4, w * 2, 0.9))
	var best := Vector3(q.x, ground, q.y)
	var least := INF
	for i in parts.size():
		var r: Rect2 = parts[i]
		var c := q.clamp(r.position, r.end)
		var h := _height(i, c.y)
		var d := c.distance_to(q) + absf(h - ground) * 0.01
		if absf(h - ground) <= STEP and d < least:
			least = d
			best = Vector3(c.x, h, c.y)
	var to := world(Vector2(best.x, best.z))
	return Vector3(to.x, best.y, to.y)
