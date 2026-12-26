class_name Teleporter
extends Node3D
## Short jumps: push the right stick forward to aim, let go to land there. A jump never
## goes through a wall, a cubicle wall or a shut door, and landing makes a noise unless
## the player is low.

const FAR := 4.0  # metres
const DOTS := 18

var aiming := false
var target := Vector2.ZERO
var landing := {}  # see land() in walker.gd

var _ready_again := true  # the stick has been back to the middle
var _dots := MultiMeshInstance3D.new()
var _ring := MeshInstance3D.new()


func _ready() -> void:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = RayButton.BLUE
	var ball := SphereMesh.new()
	ball.radius = 0.009
	ball.height = 0.018
	ball.radial_segments = 6
	ball.rings = 3
	ball.material = material
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = ball
	multi.instance_count = DOTS
	_dots.multimesh = multi
	var torus := TorusMesh.new()
	torus.inner_radius = 0.18
	torus.outer_radius = 0.22
	torus.rings = 8
	torus.ring_segments = 4
	torus.material = material
	_ring.mesh = torus
	for node: Node3D in [_dots, _ring]:
		node.top_level = true
		node.visible = false
		add_child(node)


## Returns true when the player lets go: main.gd then moves them to `target`.
func update(hand: Hand, head: Vector3, level: Level, walker: Walker) -> bool:
	if not hand.tracked:
		cancel()
		return false
	if aiming:
		if hand.stick.length() < 0.35:
			cancel()
			_ready_again = true
			return true
		_aim(hand.aim.global_transform, Vector2(head.x, head.z), level, walker)
	elif hand.stick.length() < 0.35:
		_ready_again = true
	elif _ready_again:
		_ready_again = false
		if hand.stick.y > 0.6 and absf(hand.stick.x) < 0.6:
			aiming = true
			_aim(hand.aim.global_transform, Vector2(head.x, head.z), level, walker)
		elif absf(hand.stick.x) <= 0.7:
			_ready_again = true  # not pushed far enough yet
	return false


func cancel() -> void:
	aiming = false
	_ready_again = false
	_dots.visible = false
	_ring.visible = false


## Follows a thrown curve down to the floor.
func _aim(from: Transform3D, here: Vector2, level: Level, walker: Walker) -> void:
	var start := from.origin
	var v := -from.basis.z * 5.0
	var fall := 0.0
	var rise := 0.0
	for again in 4 if walker.stairs else 1:  # on stairs it falls further, or less far
		fall = (v.y + sqrt(v.y * v.y + 2.0 * 9.8 * maxf(start.y - walker.ground - rise, 0.05))) / 9.8
		var at := start + v * fall
		landing = walker.land(level, here, here + (Vector2(at.x, at.z) - here).limit_length(FAR))
		rise = landing.ground - walker.ground
	target = landing.at
	var across := Vector3(target.x - start.x, 0, target.y - start.z) / fall
	for i in DOTS:
		var t := fall * (i + 1.0) / (DOTS + 1.0)
		_dots.multimesh.set_instance_transform(i, Transform3D(Basis(), start + across * t + Vector3.UP * (v.y * t - 4.9 * t * t + rise * t / fall)))
	_ring.global_position = Vector3(target.x, landing.ground + 0.02, target.y)
	_dots.visible = true
	_ring.visible = true
