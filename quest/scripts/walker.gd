class_name Walker
extends RefCounted
## Moves the player: the left stick walks, the right stick turns in steps (and jumps,
## see teleporter.gd). Real steps count too. Walls push back. Crouching is real: whoever
## lowers their head enough moves slowly, but without a sound.

const RADIUS := 0.22
const FAST := 1.9  # metres a second, with the stick all the way
const CROUCHED := 0.95
const TURN := deg_to_rad(45.0)
const LOW := 0.78  # eyes below this part of their usual height count as crouched
const STRIDE := 0.75

var stature := 1.6  # how high the eyes are when standing, or when sitting for who plays seated
var low := false  # crouched
var speed := 0.0  # from the stick
var noise := 0.0  # metres one can be heard from, right now
var stepped := false  # a foot came down this frame
var ground := 0.0  # height of what the player stands on; only stairs aren't at 0
var stairs: Stairs  # the ones the player is on

var _turned := true
var _since := 0.0


## Takes the player's height as it is now for standing.
func measure(camera: Node3D) -> void:
	stature = clampf(camera.global_position.y - ground, 0.9, 2.1)
	low = false


## It takes a little more to stand up again than to crouch, so that it doesn't flicker.
func _feel_height(delta: float, camera: Node3D) -> void:
	var now := camera.global_position.y - ground
	if now > stature:  # they weren't standing up straight before
		stature = minf(move_toward(stature, now, delta * 0.6), 2.1)
	low = now < stature * (LOW + (0.04 if low else 0.0))


## Goes to a spot, or as near as walls, shut doors and stairs allow.
func go(level: Level, to: Vector2) -> Vector2:
	if stairs:
		var q := stairs.local(to)
		if q.y >= -0.02 or absf(q.x) > Stairs.DOOR / 2.0 or absf(ground) > 0.2 or not level.is_open(stairs.door):
			var s := stairs.stand(to, ground, level.is_open(stairs.door))
			ground = s.y
			return Vector2(s.x, s.z)
		leave_stairs()
	var p := level.slide(to, RADIUS)
	for s in level.stairs:
		if level.is_open(s.door) and s.covers(p):
			stairs = s
			return go(level, p)
	return p


func leave_stairs() -> void:
	stairs = null
	ground = 0.0


## Where a jump towards `to` ends, as a walker standing there. On stairs it follows the steps.
func land(level: Level, here: Vector2, to: Vector2) -> Dictionary:
	var on := stairs != null
	for s in level.stairs:
		on = on or level.is_open(s.door) and s.covers(to)
	if not on:
		return {"at": level.land(here, to, RADIUS), "ground": 0.0, "stairs": null}
	var w := Walker.new()
	w.ground = ground
	w.stairs = stairs
	var p := here
	var n := ceili(here.distance_to(to) / 0.1)
	for i in n:
		var next := here.lerp(to, (i + 1.0) / n)
		var got := w.go(level, next)
		if got.distance_to(next) > 0.05 and i > 2:
			break
		p = got
	w.go(level, p)
	return {"at": p, "ground": w.ground, "stairs": w.stairs}


## Moves `origin` for one frame.
func update(delta: float, origin: Node3D, camera: Node3D, left: Vector2, right: Vector2, level: Level) -> void:
	origin.position.y = ground
	_feel_height(delta, camera)

	# Turning, around the head
	if absf(right.x) < 0.35:
		_turned = false
	elif absf(right.x) > 0.7 and not _turned:
		_turned = true
		var pivot := camera.global_position
		origin.global_transform = Transform3D(Basis(), pivot) * Transform3D(Basis(Vector3.UP, -signf(right.x) * TURN), Vector3.ZERO) * Transform3D(Basis(), -pivot) * origin.global_transform

	# Walking, the way the head looks
	var push := left if left.length() > 0.2 else Vector2.ZERO
	push = push.limit_length(1.0)
	speed = push.length() * (CROUCHED if low else FAST)
	var ahead := -camera.global_basis.z
	if Vector2(ahead.x, ahead.z).length() < 0.3:
		ahead = camera.global_basis.y * (1.0 if ahead.y < 0.0 else -1.0)  # looking at the feet, or the ceiling
	ahead = Vector3(ahead.x, 0, ahead.z).normalized()
	var by := (ahead * push.y + ahead.cross(Vector3.UP) * push.x) * (speed / maxf(push.length(), 0.001)) * delta
	var at := Vector2(camera.global_position.x, camera.global_position.z)
	if stairs == null:
		level.shove(at + Vector2(by.x, by.z), RADIUS, delta)
	var to := go(level, at + Vector2(by.x, by.z))
	origin.global_position += Vector3(to.x - at.x, 0, to.y - at.y)
	origin.position.y = ground

	# Footsteps: quiet when slow, silent when low
	noise = 0.0
	stepped = false
	if speed > 0.0:
		_since += speed * delta
		if _since > STRIDE:
			_since = 0.0
			stepped = true
			noise = 0.0 if low else 4.5 if speed > 1.3 else 1.8
	else:
		_since = STRIDE * 0.6


## Stands the player at a spot, facing `turn` (0 looks north).
static func put(origin: Node3D, camera: Node3D, at: Vector3, turn: float) -> void:
	var ahead := -camera.global_basis.z
	if Vector2(ahead.x, ahead.z).length() < 0.2:
		ahead = camera.global_basis.y
	origin.global_transform = Transform3D(Basis(Vector3.UP, turn - atan2(-ahead.x, -ahead.z)), Vector3.ZERO) * origin.global_transform
	var cam := camera.global_position
	origin.global_position += Vector3(at.x - cam.x, 0, at.z - cam.z)
