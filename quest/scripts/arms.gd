class_name Arms
extends SkeletonModifier3D
## Puts a guard's gun where it belongs and both hands on it, on top of whatever the body
## is doing: the arms reach for it (two bones each), the hands turn to it, and the
## fingers close around it. The model's own movements leave the hand open.

const LEFT := 0
const RIGHT := 1
const HAND := 0.105  # metres from the wrist to the middle of the palm
const PALM := 0.034  # from the bones to the skin of it

var kind := Guns.Kind.PISTOL
var raised := 0.0  # 0 carried, 1 aimed
var tilt := 0.0  # radians up, while aiming
var kick := 0.0  # 1 at a shot
var sunk := 0.0  # metres, when sitting

var _bones: Array[Dictionary] = []  # of each arm: { upper, lower, wrist, hand: Basis }
var _to_body: Basis  # from the skeleton's axes to those of a guard looking to -z
var _scale := 1.0
var _torso := 0
var _neck := 0
var _chest := 0
var _chest_rest := Vector3.ZERO
var _gun := MeshInstance3D.new()


func setup(skeleton: Skeleton3D, body: Node3D, which: Guns.Kind, material: Material) -> void:
	kind = which
	name = "Arms"
	var t := Transform3D()
	var up: Node = skeleton
	while up != body:
		t = (up as Node3D).transform * t
		up = up.get_parent()
	_scale = t.basis.get_scale().x
	_to_body = t.basis.orthonormalized()
	_torso = skeleton.find_bone("Torso")
	_neck = skeleton.find_bone("Neck")
	_chest = skeleton.find_bone("Chest")
	_chest_rest = _to_body * skeleton.get_bone_global_rest(_chest).origin * _scale
	for s: String in ["L", "R"]:
		var bone := func(n: String) -> int: return skeleton.find_bone(n + "." + s)
		var at := func(n: String) -> Vector3: return _to_body * skeleton.get_bone_global_rest(bone.call(n)).origin
		# The hand's own axes at rest: along the fingers, to the thumb, and out of the palm.
		var fingers: Vector3 = (at.call("Middle2") - at.call("Wrist")).normalized()
		var thumb: Vector3 = at.call("Index2") - at.call("Pinky2")
		thumb = (thumb - fingers * thumb.dot(fingers)).normalized()
		var out := fingers.cross(thumb) if s == "L" else thumb.cross(fingers)
		var hand := Basis(fingers, thumb, out)
		_bones.append({
			"upper": bone.call("UpperArm"), "lower": bone.call("LowerArm"), "wrist": bone.call("Wrist"),
			"hand": (_to_body * skeleton.get_bone_global_rest(bone.call("Wrist")).basis).inverse() * hand,
			"l1": at.call("UpperArm").distance_to(at.call("LowerArm")) * _scale, "l2": at.call("LowerArm").distance_to(at.call("Wrist")) * _scale,
		})
		_close(skeleton, s, fingers.cross(out))
	skeleton.add_child(self)
	_gun.mesh = Guns.mesh(kind)
	_gun.material_override = material
	skeleton.add_child(_gun)


## Bends the fingers around a handle, for good: no movement touches them (see Guard).
func _close(skeleton: Skeleton3D, s: String, axis: Vector3) -> void:
	var bends := {"2": 0.95, "3": 1.0, "4": 0.8}
	for f: String in ["Index", "Middle", "Ring", "Pinky", "Thumb"]:
		for joint: String in bends:
			var b := skeleton.find_bone(f + joint + "." + s)
			if b < 0:
				continue
			var a: float = bends[joint]
			if f == "Thumb":
				a = 0.45
			elif f == "Index" and s == "R":  # on the trigger
				a = {"2": 0.35, "3": 0.9, "4": 0.6}[joint]
			var own := (_to_body * skeleton.get_bone_global_rest(b).basis).orthonormalized().inverse() * axis
			skeleton.set_bone_pose_rotation(b, skeleton.get_bone_rest(b).basis.get_rotation_quaternion() * Quaternion(own.normalized(), a))


func _process_modification() -> void:
	var s := get_skeleton()
	var hold: Dictionary = Guns.HOLDS[kind]
	var up := smoothstep(0.0, 1.0, raised)
	# The chest turns so that the left arm reaches; the head keeps looking ahead.
	var twist := lerpf(hold.carry_turn, hold.aim_turn, up)
	if twist != 0.0:
		var neck := _turn_of(s, _neck)
		_set_turn(s, _torso, Basis(Vector3.UP, -twist) * _turn_of(s, _torso))
		_set_turn(s, _neck, neck)
	var sway := (_place_of(s, _chest) - _chest_rest) * 0.7 - Vector3(0, sunk * 0.3, 0)
	var at: Vector3 = (hold.carry as Vector3).lerp(hold.aim, up) + sway + Vector3(0, kick * 0.02, kick * 0.05)
	var turn := Basis(Guns.along(hold.carry_to).get_rotation_quaternion().slerp(Quaternion(Vector3.RIGHT, tilt), up)) * Basis(Vector3.RIGHT, kick * 0.22)
	# The right hand wraps the grip from the right, its fingers along the barrel.
	var right := Basis(-turn.z, turn.y, -turn.x)
	var elbow := Vector3(0.75, -1.0, 0.25).lerp(Vector3(0.9, -0.8, 0.1), up)
	var wrist := _reach(s, _bones[RIGHT], at - right.x * HAND - right.z * PALM, right, elbow)
	at = wrist + right.x * HAND + right.z * PALM  # it's in the hand, however far that came
	_gun.transform = Transform3D(_to_body.inverse() * turn * Basis.from_scale(Vector3.ONE / _scale), _to_body.inverse() * at / _scale)
	var left: Basis
	if kind == Guns.Kind.PISTOL:  # around the other hand
		var f := (turn * Vector3(0.5, -0.12, -0.86)).normalized()
		var t := (turn.y - f * turn.y.dot(f)).normalized()
		left = Basis(f, t, f.cross(t))
	else:  # from below
		var f := (turn * Vector3(0.72, 0.1, -0.68)).normalized()
		var n := (turn.y - f * turn.y.dot(f)).normalized()
		left = Basis(f, n.cross(f), n)
	var out := PALM + (0.0 if kind != Guns.Kind.PISTOL else 0.028)
	_reach(s, _bones[LEFT], at + turn * (hold.left as Vector3) - left.x * HAND - left.z * out, left, Vector3(-0.7, -1.0, 0.1))


func _turn_of(s: Skeleton3D, bone: int) -> Basis:
	return _to_body * s.get_bone_global_pose(bone).basis.orthonormalized()


func _place_of(s: Skeleton3D, bone: int) -> Vector3:
	return _to_body * s.get_bone_global_pose(bone).origin * _scale


func _set_turn(s: Skeleton3D, bone: int, turn: Basis) -> void:
	var above := _turn_of(s, s.get_bone_parent(bone))
	s.set_bone_pose_rotation(bone, (above.inverse() * turn).get_rotation_quaternion())


## Brings a wrist to a place, with the elbow on the side of `pole`, and turns the hand.
## Returns where the wrist got to.
func _reach(s: Skeleton3D, arm: Dictionary, to: Vector3, hand: Basis, pole: Vector3) -> Vector3:
	var from := _place_of(s, arm.upper)
	var way := to - from
	var d := clampf(way.length(), 0.08, (arm.l1 + arm.l2) * 0.995)
	way = way.normalized()
	to = from + way * d
	var bend: float = acos(clampf((arm.l1 * arm.l1 + d * d - arm.l2 * arm.l2) / (2.0 * arm.l1 * d), -1.0, 1.0))
	var side := (pole - way * pole.dot(way)).normalized()
	var elbow: Vector3 = from + (way * cos(bend) + side * sin(bend)) * arm.l1
	_point(s, arm.upper, elbow - from)
	_point(s, arm.lower, to - elbow)
	_set_turn(s, arm.wrist, hand * (arm.hand as Basis).inverse())
	return to


## Turns a bone the shortest way to lie along `to`.
func _point(s: Skeleton3D, bone: int, to: Vector3) -> void:
	var now := _turn_of(s, bone)
	_set_turn(s, bone, Basis(Quaternion(now.y.normalized(), to.normalized())) * now)
