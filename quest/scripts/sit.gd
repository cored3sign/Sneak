class_name Sit
extends SkeletonModifier3D
## Sits a guard down, and lets the head sink when they nod off. The model has no such
## movement, so this bends the legs and lowers the body on top of whatever it's doing.

var seated := 0.0  # 0 stands, 1 sits
var nod := 0.0  # 1 has the chin on the chest
var drop := 0.0  # metres the body is lowered by, now
var together := 0.0  # radians the knees are turned inwards

var _down := 0.0  # in the skeleton's own units
var _scale := 1.0
var _body := 0
var _hips := 0
var _to_body := Basis()
var _bind := {}  # bone -> how it is with the body straight: the pose it was made in
var _bend := {}  # bone -> [axis in its own space, radians], for nodding
var _legs := []  # [upper leg, lower leg, foot, 1 or -1 for the way inwards]
var _breath := randf() * TAU
var _up := Vector3.UP  # in the skeleton's own space


func setup(skeleton: Skeleton3D, body: Node3D) -> void:
	name = "Sit"
	var t := Transform3D()
	var up: Node = skeleton
	while up != body:
		t = (up as Node3D).transform * t
		up = up.get_parent()
	_scale = t.basis.get_scale().x
	_to_body = t.basis.orthonormalized()
	# The rest pose is somebody standing askew; the skin knows what's straight.
	for part: MeshInstance3D in skeleton.find_children("*", "MeshInstance3D", true, false):
		if part.skin == null:
			continue
		for i in part.skin.get_bind_count():
			var bone := part.skin.get_bind_bone(i)
			if part.skin.get_bind_name(i) != "":
				bone = skeleton.find_bone(part.skin.get_bind_name(i))
			var made := part.skin.get_bind_pose(i).affine_inverse()
			_bind[bone] = Transform3D(made.basis.orthonormalized(), made.origin)
	_body = skeleton.find_bone("Body")
	_hips = skeleton.find_bone("Hips")
	drop = maxf((_to_body * skeleton.get_bone_global_rest(skeleton.find_bone("UpperLeg.L")).origin * _scale).y - 0.56, 0.0)
	_down = drop / _scale
	drop = 0.0
	for s: String in ["L", "R"]:
		_legs.append([skeleton.find_bone("UpperLeg." + s), skeleton.find_bone("LowerLeg." + s), skeleton.find_bone("Foot." + s), -1.0 if s == "L" else 1.0])
	for part: Array in [["Torso", 0.10], ["Neck", 0.42], ["Head", 0.42]]:
		var b := skeleton.find_bone(part[0])
		_bend[b] = [((_to_body * _bind[b].basis).inverse() * Vector3.RIGHT).normalized(), -part[1]]
	_up = (_to_body.inverse() * Vector3.UP).normalized()
	skeleton.add_child(self)


func breathe(delta: float) -> void:
	_breath += delta * 1.5


## Turns a bone towards how it was made, turned by `by` as seen from the body.
func _aim(s: Skeleton3D, bone: int, by: Quaternion) -> void:
	var to: Basis = _to_body.inverse() * Basis(by) * _to_body * _bind[bone].basis
	var own := s.get_bone_global_pose(s.get_bone_parent(bone)).basis.orthonormalized().inverse() * to
	s.set_bone_pose_rotation(bone, s.get_bone_pose_rotation(bone).slerp(own.get_rotation_quaternion(), seated))


func _process_modification() -> void:
	drop = _down * _scale * seated
	if seated <= 0.001 and nod <= 0.001:
		return
	var s := get_skeleton()
	if seated > 0.001:
		s.set_bone_pose_position(_body, s.get_bone_pose_position(_body) - s.get_bone_global_pose(s.get_bone_parent(_body)).basis.inverse() * _up * _down * seated)
		var hips := s.get_bone_global_pose(_hips).basis.orthonormalized()
		_aim(s, _body, Quaternion.IDENTITY)
		s.set_bone_pose_rotation(_hips, (s.get_bone_global_pose(_body).basis.orthonormalized().inverse() * hips).get_rotation_quaternion())
		for leg: Array in _legs:
			var inward := Quaternion(Vector3.UP, together * leg[3])
			_aim(s, leg[0], inward * Quaternion(Vector3.RIGHT, deg_to_rad(84.0)))
			_aim(s, leg[1], inward * Quaternion(Vector3.RIGHT, deg_to_rad(-2.0)))
			var knee: Transform3D = _bind[leg[1]]
			var ankle := s.get_bone_global_pose(leg[1]) * (knee.affine_inverse() * (_bind[leg[2]] as Transform3D).origin)
			var above := s.get_bone_global_pose(s.get_bone_parent(leg[2])).affine_inverse()
			s.set_bone_pose_position(leg[2], s.get_bone_pose_position(leg[2]).lerp(above * ankle, seated))
			_aim(s, leg[2], inward)
	if nod > 0.001:
		for b: int in _bend:
			s.set_bone_pose_rotation(b, s.get_bone_pose_rotation(b) * Quaternion(_bend[b][0], _bend[b][1] * nod * (1.0 + sin(_breath) * 0.07)))
