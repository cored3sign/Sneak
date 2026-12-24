class_name Walker
extends RefCounted
## Moves the player: the left stick walks, the right stick turns in steps (and jumps,
## see teleporter.gd), A or X crouches. Real steps and real crouching count too. Walls push back.

const RADIUS := 0.22
const FAST := 1.9  # metres a second, with the stick all the way
const CROUCHED := 0.95
const TURN := deg_to_rad(45.0)
const DROP := 0.6  # how far the button lowers the player
const LOW := 1.25  # eyes below this count as crouched
const STRIDE := 0.75

var crouching := false  # by button
var speed := 0.0  # from the stick
var noise := 0.0  # metres one can be heard from, right now
var stepped := false  # a foot came down this frame

var _drop := 0.0
var _turned := true
var _since := 0.0


func is_low(camera: Node3D) -> bool:
	return camera.global_position.y < LOW


## Moves `origin` for one frame.
func update(delta: float, origin: Node3D, camera: Node3D, left: Vector2, right: Vector2, level: Level) -> void:
	# Crouching by button
	var want := DROP if crouching else 0.0
	_drop = move_toward(_drop, want, delta * 2.4)
	origin.position.y = -_drop

	# Turning, around the head
	if absf(right.x) < 0.35:
		_turned = false
	elif absf(right.x) > 0.7 and not _turned:
		_turned = true
		var pivot := camera.global_position
		origin.global_transform = Transform3D(Basis(), pivot) * Transform3D(Basis(Vector3.UP, -signf(right.x) * TURN), Vector3.ZERO) * Transform3D(Basis(), -pivot) * origin.global_transform

	# Walking, the way the head looks
	var low := is_low(camera)
	var push := left if left.length() > 0.2 else Vector2.ZERO
	push = push.limit_length(1.0)
	speed = push.length() * (CROUCHED if low else FAST)
	var ahead := -camera.global_basis.z
	if Vector2(ahead.x, ahead.z).length() < 0.3:
		ahead = camera.global_basis.y * (1.0 if ahead.y < 0.0 else -1.0)  # looking at the feet, or the ceiling
	ahead = Vector3(ahead.x, 0, ahead.z).normalized()
	var by := (ahead * push.y + ahead.cross(Vector3.UP) * push.x) * (speed / maxf(push.length(), 0.001)) * delta
	var at := Vector2(camera.global_position.x, camera.global_position.z)
	var to := level.slide(at + Vector2(by.x, by.z), RADIUS)
	origin.global_position += Vector3(to.x - at.x, 0, to.y - at.y)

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
