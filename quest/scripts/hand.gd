class_name Hand
extends Node3D
## One hand, as a real one, posed by what the fingers do on the Touch controller:
##   index finger   off the trigger: it points. On it: it bends. Pulled: it pinches.
##   thumb          off the buttons: it's up. On a button or the stick: it's down.
##   the other three  the grip button, which can't tell them apart.
## The tip of the index finger pokes, thumb and index pinch, and the whole hand grabs.
## The model is WebXR's generic hand (see models/LICENSES.md), with 25 joints.

const FINGERS := ["thumb", "index-finger", "middle-finger", "ring-finger", "pinky-finger"]
const PARTS := ["metacarpal", "phalanx-proximal", "phalanx-intermediate", "phalanx-distal", "tip"]
## How far each joint bends in a fist, in radians.
const BENDS := {"metacarpal": 0.0, "phalanx-proximal": 1.35, "phalanx-intermediate": 1.7, "phalanx-distal": 0.95, "tip": 0.0}
const THUMB_BENDS := {"metacarpal": 0.25, "phalanx-proximal": 0.55, "phalanx-distal": 0.85, "tip": 0.0}
const SKIN := Color(0.80, 0.60, 0.47)
const ON := 0.5
const OFF := 0.3

var side := "right"
var aim := XRController3D.new()
var stick := Vector2.ZERO
var pull := 0.0  # trigger, 0 to 1
var squeeze := 0.0  # grip, 0 to 1
var on_trigger := false  # the finger rests on it
var thumb_down := false
var tracked := false
var simulated := false  # set by tests that run without a headset

var pinching := false
var just_pinched := false
var gripping := false
var just_gripped := false
var just_pulled := false  # the trigger, for pointing from afar
var holding: Grip

var tip := Vector3.ZERO  # of the index finger, smoothed, global
var last_tip := Vector3.ZERO  # a frame ago
var tips: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]  # all five, thumb first
var last_tips: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
var pinch_at := Vector3.ZERO  # between thumb and index
var palm := Vector3.ZERO
var wrist := Node3D.new()  # follows the wrist; keycards hang here

var swing := 0.45  # how far the thumb goes across the palm
var curls := [0.0, 0.0, 0.2, 0.2, 0.2]  # 0 straight, 1 bent, now

var _was_tracked := false
var _raw := Vector3.ZERO
var _velocity := Vector3.ZERO
var _hint := Label3D.new()
var _skeleton: Skeleton3D
var _bones := {}  # joint name -> bone
var _rest := {}  # joint name -> Transform3D
var _pose := {}  # joint name -> Transform3D, now
var _model: Node3D
var _skin := ShaderMaterial.new()
var _sleeve: ShaderMaterial


func setup(which: String) -> Hand:
	side = which
	name = which.capitalize() + "Hand"
	aim.tracker = StringName(which + "_hand")
	aim.pose = &"aim"
	add_child(aim)
	_build()
	return self


func pulse(strength := 0.35, seconds := 0.02) -> void:
	aim.trigger_haptic_pulse("haptic", 0.0, strength, seconds, 0.0)


## What the buttons do, floating over the hand. "" hides it.
func hint(text: String) -> void:
	_hint.text = text


func show_hint(on: bool) -> void:
	_hint.visible = on


## How bright it is where the hand is.
func light(glow: Vector3) -> void:
	_skin.set_shader_parameter("glow", glow)
	_sleeve.set_shader_parameter("glow", glow)


func update(delta: float) -> void:
	tracked = simulated or aim.get_is_active() and aim.get_has_tracking_data()
	visible = tracked
	if not simulated:
		pull = aim.get_float("trigger") if tracked else 0.0
		squeeze = aim.get_float("grip") if tracked else 0.0
		stick = aim.get_vector2("primary") if tracked else Vector2.ZERO
		on_trigger = tracked and aim.is_button_pressed("trigger_touch")
		thumb_down = tracked and (aim.is_button_pressed("ax_touch") or aim.is_button_pressed("by_touch") or aim.is_button_pressed("primary_touch"))
	var was_pinching := pinching
	var was_gripping := gripping
	pinching = tracked and pull > (OFF if pinching else ON)
	gripping = tracked and squeeze > (OFF if gripping else ON)
	just_pinched = pinching and not was_pinching
	just_pulled = just_pinched
	just_gripped = gripping and not was_gripping
	_bend(delta)
	last_tip = tip
	last_tips = tips.duplicate()
	var place := _skeleton.global_transform
	for i in 5:
		tips[i] = place * (_pose[FINGERS[i] + "-tip"] as Transform3D).origin
	pinch_at = (tips[0] + tips[1]) / 2.0
	palm = place * ((_pose["middle-finger-metacarpal"] as Transform3D).origin.lerp((_pose["middle-finger-phalanx-proximal"] as Transform3D).origin, 0.75) + _palm_side() * 0.025)
	if tracked:
		_smooth_tip(tips[1], delta)
	if not _was_tracked:
		last_tips = tips.duplicate()
	_was_tracked = tracked


## Out of the palm, in the model's own space.
func _palm_side() -> Vector3:
	return -(_pose["middle-finger-metacarpal"] as Transform3D).basis.y


## Where the n-th keycard hangs on the sleeve, in the wrist's space: flat on the back of
## the arm, to be read by its owner.
func badge(n: int) -> Transform3D:
	var up := wrist.transform.basis.inverse() * (_rest["middle-finger-metacarpal"] as Transform3D).basis.y
	up = Vector3(up.x, 0, up.z).normalized()
	var along := Vector3.UP
	return Transform3D(Basis(along.cross(up), along, up), up * 0.049 + along * (0.07 + n * 0.022) + up * n * 0.0015)


## Moves every joint towards what the fingers are doing.
func _bend(delta: float) -> void:
	var fist := squeeze
	var index := pull * lerpf(0.61, 1.0, fist) if pull > 0.03 else 0.16 if on_trigger else 0.0
	var thumb := 0.0
	if pull > 0.03:
		thumb = lerpf(0.35, lerpf(0.85, 1.0, fist), pull)
	elif thumb_down:
		thumb = lerpf(0.45, 0.8, fist)
	else:
		thumb = 0.0
	var others := 0.22 + 0.78 * fist
	var want := [thumb, maxf(index, 0.0), others, others * 1.02, others * 1.04]
	var moved := false
	for i in 5:
		var next: float = lerpf(curls[i], want[i], minf(delta * 22.0, 1.0)) if delta < 0.5 else want[i]
		moved = moved or absf(next - curls[i]) > 0.0005
		if absf(next - curls[i]) > 0.0005 or delta >= 0.5:
			curls[i] = next
	if moved:
		_set_pose()


func _set_pose() -> void:
	_pose["wrist"] = _rest["wrist"]
	for f in 5:
		var before := "wrist"
		for part: String in PARTS:
			var joint: String = FINGERS[f] + "-" + part
			if not _rest.has(joint):
				continue
			var bend: float = (THUMB_BENDS[part] if f == 0 else BENDS[part]) * curls[f]
			var local: Transform3D = (_rest[before] as Transform3D).affine_inverse() * (_rest[joint] as Transform3D)
			var turn := Basis(Vector3.RIGHT, -bend)
			if f == 0 and part == "metacarpal":  # it also swings across the palm
				turn = Basis(Vector3.UP, (swing if side == "right" else -swing) * curls[0]) * turn
			_pose[joint] = (_pose[before] as Transform3D) * local * Transform3D(turn, Vector3.ZERO)
			before = joint
	for joint: String in _pose:
		var t: Transform3D = _pose[joint]
		_skeleton.set_bone_pose_position(_bones[joint], t.origin)
		_skeleton.set_bone_pose_rotation(_bones[joint], t.basis.get_rotation_quaternion())


## Steady when the hand moves slowly, quick when it moves fast ("one euro" filter).
func _smooth_tip(raw: Vector3, delta: float) -> void:
	if not _was_tracked or raw.distance_to(_raw) > 0.4 or delta <= 0.0:
		_raw = raw
		tip = raw
		last_tip = raw
		_velocity = Vector3.ZERO
		return
	_velocity = _velocity.lerp((raw - _raw) / delta, _alpha(1.0, delta))
	_raw = raw
	tip = tip.lerp(raw, _alpha(6.0 + 50.0 * _velocity.length(), delta))


static func _alpha(cutoff: float, delta: float) -> float:
	return 1.0 / (1.0 + 1.0 / (TAU * cutoff * delta))


## The player was moved, so the fingertip didn't travel through anything.
func jump(by: Vector3) -> void:
	tip += by
	last_tip += by
	_raw += by
	for i in 5:
		tips[i] += by
		last_tips[i] += by


func _build() -> void:
	_model = (load("res://models/hand_%s.glb" % side) as PackedScene).instantiate()
	# The model's fingers point down (-y) with the thumb towards -z. Point them ahead,
	# thumb up, and roll the palm a little towards the floor, as when holding a Touch.
	var s := 1.0 if side == "right" else -1.0
	var ahead := Basis(Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(0, -1, 0))
	_model.transform = Transform3D(Basis(Vector3.BACK, -0.42 * s) * ahead, Vector3(-0.014 * s, -0.026, 0.066))
	aim.add_child(_model)
	_skeleton = _model.find_children("*", "Skeleton3D")[0]
	for i in _skeleton.get_bone_count():
		var joint := _skeleton.get_bone_name(i)
		_bones[joint] = i
		_rest[joint] = _skeleton.get_bone_global_rest(i)
	_pose = _rest.duplicate()
	var body: MeshInstance3D = _skeleton.find_children("*", "MeshInstance3D")[0]
	_skin.shader = preload("res://shaders/skin.gdshader")
	body.mesh = _colored(body.mesh)
	body.set_surface_override_material(0, _skin)
	body.custom_aabb = AABB(Vector3.ONE * -0.3, Vector3.ONE * 0.6)
	_dress()
	curls = [0.0, 0.0, 0.22, 0.22, 0.22]
	_set_pose()
	_hint.font_size = 40
	_hint.pixel_size = 0.0003
	_hint.outline_size = 14
	_hint.outline_modulate = Color(0.05, 0.06, 0.08)
	_hint.modulate = Color.WHITE
	_hint.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_hint.position = Vector3(0, 0.09, 0.03)
	aim.add_child(_hint)


## A sleeve, so that the arm doesn't end at the wrist.
func _dress() -> void:
	_sleeve = Shapes.paint(Color(0.21, 0.25, 0.31), 0.05)
	var w: Transform3D = _rest["wrist"]
	var back := (_rest["wrist"].origin - _rest["middle-finger-phalanx-proximal"].origin as Vector3).normalized()
	wrist.transform = Transform3D(Basis(Quaternion(Vector3.UP, back)), w.origin)
	_skeleton.add_child(wrist)
	var ring := Node3D.new()
	wrist.add_child(ring)
	Shapes.put(ring, Guard.stack([[0.012, 0.030, 0.030, 0], [0.016, 0.037, 0.037, 0], [0.042, 0.038, 0.038, 0], [0.046, 0.035, 0.035, 0], [0.10, 0.040, 0.041, 0], [0.17, 0.045, 0.046, 0]], 11, 5), _sleeve)


## Paints the skin: redder at the knuckles and fingertips, paler in the palm, and nails.
func _colored(from: Mesh) -> ArrayMesh:
	var arrays := from.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var colors := PackedColorArray()
	colors.resize(points.size())
	var tip_joints: Array[Transform3D] = []
	var knuckles: Array[Vector3] = []
	for f in 5:
		tip_joints.append((_rest[FINGERS[f] + "-tip"] as Transform3D).affine_inverse())
		for part: String in PARTS.slice(1, 4):
			if _rest.has(FINGERS[f] + "-" + part):
				knuckles.append(_rest[FINGERS[f] + "-" + part].origin)
	var back: Vector3 = (_rest["middle-finger-metacarpal"] as Transform3D).basis.y
	for i in points.size():
		var p := points[i]
		var c := SKIN
		var shine := 0.12
		var up := normals[i].dot(back)
		c = c.lerp(Color(0.90, 0.68, 0.57), clampf(-up, 0.0, 1.0) * 0.55)  # the palm
		var close := INF
		for k in knuckles:
			close = minf(close, p.distance_to(k))
		var knuckle := 1.0 - smoothstep(0.006, 0.017, close)
		c = c.lerp(Color(0.72, 0.42, 0.34), knuckle * (0.42 if up > 0.0 else 0.25))
		for f in 5:
			var q := tip_joints[f] * p
			var end := 1.0 - smoothstep(0.008, 0.026, q.length())
			c = c.lerp(Color(0.86, 0.50, 0.43), end * 0.5)
			var facing := (tip_joints[f].basis * normals[i]).y
			if facing > 0.55 and absf(q.x) < 0.0062 and q.z > -0.007 and q.z < 0.0085 and q.y > 0.0:
				c = Color(0.93, 0.74, 0.68) if q.z > -0.005 else Color(0.95, 0.90, 0.84)
				shine = 0.9
		colors[i] = Color(c.r, c.g, c.b, shine)
	arrays[Mesh.ARRAY_COLOR] = colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
