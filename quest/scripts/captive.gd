class_name Captive
extends Node3D
## Someone the guards keep tied to a chair. Pull both ropes off and they say thank you,
## get up, and find their own way out. Guards pay them no attention: they have other
## worries by now.
## The model is Quaternius's Business Man (see models/LICENSES.md).

signal freed
signal opens(door: String, on: bool)

const SUITS := [Color(0.2, 0.23, 0.3), Color(0.33, 0.29, 0.25), Color(0.24, 0.31, 0.29), Color(0.4, 0.4, 0.43)]
const TIES := [Color(0.6, 0.13, 0.12), Color(0.15, 0.32, 0.55), Color(0.72, 0.55, 0.15), Color(0.25, 0.42, 0.27)]
const HAIR := [Color(0.13, 0.09, 0.07), Color(0.35, 0.21, 0.12), Color(0.62, 0.47, 0.27), Color(0.5, 0.5, 0.5)]
const PACE := 1.35
const PULL := 0.16  # metres, to get a rope off

var level: Level
var is_free := false
var ropes: Array[Grip] = []

var _body := Node3D.new()
var _moves: AnimationPlayer
var _sit := Sit.new()
var _tied := Tied.new()
var _paints: Array[ShaderMaterial] = []
var _glow := Vector3.ONE * 0.6
var _voice := AudioStreamPlayer3D.new()
var _words := Label3D.new()
var _words_left := 0.0
var _way := PackedVector2Array()
var _facing := 0.0
var _begged := false
var _up := 0.0  # seconds since the last rope came off
var _playing := ""
var _at_door := ""
var _out_of_sight := 0.0


## Holds the hands behind the back.
class Tied extends Arms:
	var how := 1.0

	func setup(skeleton: Skeleton3D, body: Node3D, which: Guns.Kind, material: Material) -> void:
		super(skeleton, body, which, material)
		_gun.queue_free()

	func _process_modification() -> void:
		if how <= 0.01:
			return
		var s := get_skeleton()
		var sway := (_place_of(s, _chest) - _chest_rest) * 0.9
		for side: int in [LEFT, RIGHT]:
			var out := -1.0 if side == LEFT else 1.0
			var arm: Dictionary = _bones[side]
			var kept := [s.get_bone_pose_rotation(arm.upper), s.get_bone_pose_rotation(arm.lower), s.get_bone_pose_rotation(arm.wrist)]
			var down := Vector3(-out * 0.35, -0.9, 0.25).normalized()
			var thumb := Vector3(-out, 0.0, 0.0)
			thumb = (thumb - down * thumb.dot(down)).normalized()
			_reach(s, arm, Vector3(out * 0.07, 0.98, 0.25) + sway, Basis(down, thumb, down.cross(thumb) if side == LEFT else thumb.cross(down)), Vector3(out * 0.8, -0.1, 0.9))
			for i in 3:
				var bone: int = arm[["upper", "lower", "wrist"][i]]
				s.set_bone_pose_rotation(bone, (kept[i] as Quaternion).slerp(s.get_bone_pose_rotation(bone), how))


func setup(from: Level, about: Dictionary) -> Captive:
	level = from
	name = "Captive"
	position = Level.to_place(about.at)
	_facing = deg_to_rad(about.turn) + PI
	_body.rotation.y = _facing
	add_child(_body)
	var model: Node3D = preload("res://models/captive.glb").instantiate()
	model.rotation.y = PI
	_body.add_child(model)
	_moves = model.find_child("AnimationPlayer")
	for which in ["Walk", "Idle_Neutral"]:
		_moves.get_animation("CharacterArmature|" + which).loop_mode = Animation.LOOP_LINEAR
	var n := absi(hash([level.number, about.room, about.at[0]]))
	var skin: Color = Looks.SKINS[n % Looks.SKINS.size()]
	var hair: Color = HAIR[n / 7 % HAIR.size()]
	var colors := {
		"Suit": SUITS[n / 3 % SUITS.size()], "Black": Color(0.09, 0.08, 0.08), "White": Color(0.86, 0.86, 0.83), "Tie": TIES[n / 5 % TIES.size()],
		"Skin": skin, "Hair": hair, "Eyebrows": hair.darkened(0.2), "Eye": Color(0.06, 0.05, 0.05),
	}
	for c: String in colors:
		colors[c] = Shapes.paint(colors[c], 0.08)
		_paints.append(colors[c])
	for part: MeshInstance3D in model.find_children("*", "MeshInstance3D"):
		for i in part.mesh.get_surface_count():
			part.set_surface_override_material(i, colors.get(part.mesh.surface_get_material(i).resource_name, colors["Suit"]))
	var skeleton: Skeleton3D = model.find_children("*", "Skeleton3D")[0]
	_sit.setup(skeleton, _body)
	_sit.seated = 1.0
	_sit.nod = 0.35
	_sit.together = 0.13
	_tied.setup(skeleton, _body, Guns.Kind.PISTOL, null)
	_move("Idle_Neutral")
	_tie("chest", Vector3(0, 0.93, -0.03), Vector3(0.5, 0.13, 0.45))
	_tie("ankles", Vector3(0, 0.17, -0.45), Vector3(0.3, 0.12, 0.2))
	_words.font_size = 56
	_words.pixel_size = 0.0014
	_words.outline_size = 16
	_words.outline_modulate = Color(0.04, 0.05, 0.07)
	_words.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_words.position.y = 1.62
	_words.visible = false
	add_child(_words)
	_voice.position.y = 1.4
	_voice.unit_size = 3.0
	_voice.max_distance = 14.0
	add_child(_voice)
	return self


## A few turns of rope, to be pulled off by hand.
func _tie(which: String, at: Vector3, size: Vector3) -> void:
	var g := Grip.new().setup(size)
	g.name = which
	g.position = at
	var hemp := Shapes.paint(Color(0.66, 0.53, 0.33), 0.03)
	_paints.append(hemp)
	var parts := []
	for turn in 3:
		var y := (turn - 1) * size.y * 0.3
		var n := 12
		for i in n:
			var a := TAU * i / n
			var b := TAU * (i + 1) / n
			var p := Vector3(cos(a) * size.x / 2.0, y + sin(a * 2.0 + turn) * 0.006, sin(a) * size.z / 2.0)
			var q := Vector3(cos(b) * size.x / 2.0, y + sin(b * 2.0 + turn) * 0.006, sin(b) * size.z / 2.0)
			parts.append([Vector3(0.018, 0.018, p.distance_to(q) + 0.008), (p + q) / 2.0, Vector3(0, atan2(q.x - p.x, q.z - p.z), 0)])
	parts.append([Vector3(0.05, 0.045, 0.035), Vector3(0.03, 0, -size.z / 2.0 - 0.008), Vector3(0, 0, 0.5)])
	parts.append([Vector3(0.013, 0.1, 0.013), Vector3(0.05, -0.05, -size.z / 2.0 - 0.012), Vector3(0, 0, 0.3)])
	Shapes.boxes(g, parts, hemp)
	_body.add_child(g)
	ropes.append(g)
	var from := [Vector3.ZERO]
	g.on_take = func(hand: Hand) -> void: from[0] = hand.palm
	g.on_hold = func(hand: Hand, _delta: float) -> void:
		var by: Vector3 = _body.global_basis.inverse() * (hand.palm - from[0])
		g.position = at + by * 0.5
		if by.length() > PULL:
			hand.pulse(0.8, 0.06)
			_loosen(g)
	g.on_drop = func(_hand: Hand) -> void: g.position = at
	g.on_far = func(_hand: Hand) -> void: _loosen(g)
	g.glow = func(on: bool) -> void: hemp.set_shader_parameter("alight", 0.45 if on else 0.0)


func _loosen(g: Grip) -> void:
	if not g in ropes:
		return
	ropes.erase(g)
	g.on_drop = Callable()
	if g.held_by:
		g.drop()
	g.enabled = false
	_play("untie")
	var t := create_tween()
	t.tween_property(g, "position", g.position * Vector3(1, 0, 1) + Vector3(0, 0.03, -0.12), 0.35).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	t.parallel().tween_property(g, "scale", Vector3(1.0, 0.35, 1.0), 0.35)
	if g.name == "chest":
		t.parallel().tween_property(_tied, "how", 0.0, 0.8)
	if ropes.is_empty():
		is_free = true
		_up = 0.0
		freed.emit()
		for left: Node in _body.find_children("*", "Grip", false, false):
			left.reparent(get_parent())  # the ropes stay behind
			get_tree().create_timer(30.0, false).timeout.connect(left.queue_free)


func say(text: String, seconds: float) -> void:
	_words.text = text
	_words.visible = true
	_words_left = seconds


func _play(which: String) -> void:
	_voice.stream = Sounds.get_stream(which)
	_voice.play()


func _move(which: String) -> void:
	if which != _playing:
		_playing = which
		_moves.play("CharacterArmature|" + which, 0.3)


func here() -> Vector2:
	return Vector2(position.x, position.z)


## Every frame. Returns false once they're gone.
func update(delta: float, head: Vector3) -> bool:
	_words_left -= delta
	if _words_left <= 0.0:
		_words.visible = false
	var far := position.distance_to(Vector3(head.x, 0, head.z))
	if not is_free:
		if not _begged and far < 2.6 and level.sees(head, position + Vector3(0, 1.1, 0), true):
			_begged = true
			_play("gasp")
			say("Psst! Get me out of these ropes!", 5.0)
		_sit.nod = move_toward(_sit.nod, 0.0 if far < 3.0 else 0.35, delta)
		return true
	var before := _up
	_up += delta
	if before < 0.5 and _up >= 0.5:
		_play("thanks")
		say("Thank you! I’ll find my own way out.", 4.5)
	_sit.nod = move_toward(_sit.nod, 0.0, delta * 2.0)
	var sat := _sit.seated
	_sit.seated = 1.0 - smoothstep(0.9, 1.9, _up)
	var ahead := Vector2(-sin(_facing), -cos(_facing)) * 0.42 * (sat - _sit.seated)  # off the chair
	position += Vector3(ahead.x, 0, ahead.y)
	_words.position.y = lerpf(1.95, 1.62, _sit.seated)
	if _up < 2.6:
		return true
	if _way.is_empty() and before < 2.6:
		_way = _somewhere_out()
	# Gone as soon as nobody is looking, or at the end of the way.
	_out_of_sight = 0.0 if level.sees(head, position + Vector3(0, 1.4, 0)) and far < 14.0 else _out_of_sight + delta
	if _out_of_sight > 1.5 or _way.is_empty() or _up > 40.0:
		if _at_door != "":
			opens.emit(_at_door, false)
		return false
	var off := _way[0] - here()
	if off.length() < 0.08:
		_way.remove_at(0)
		return true
	_face(atan2(-off.x, -off.y), delta)
	var door := level.shut_door_between(here(), here() + off.limit_length(0.8))
	if door != "":
		_at_door = door
		opens.emit(door, true)
		_move("Idle_Neutral")
		return true
	if absf(angle_difference(_facing, atan2(-off.x, -off.y))) < 0.7:
		_move("Walk")
		position += Vector3(off.x, 0, off.y).limit_length(PACE * delta)
	return true


func _face(turn: float, delta: float) -> void:
	_facing += clampf(angle_difference(_facing, turn), -4.0 * delta, 4.0 * delta)
	_body.rotation.y = _facing


## The furthest corridor or room they can get to.
func _somewhere_out() -> PackedVector2Array:
	var best := PackedVector2Array()
	var long := 0.0
	for i in 8:
		var to := level.somewhere()
		var way := level.way(here(), to) if to != Vector2.INF else PackedVector2Array()
		if not way.is_empty() and here().distance_to(way[-1]) > long:
			long = here().distance_to(way[-1])
			best = way
	return best


func light(glow: Vector3, delta := 1.0) -> void:
	_glow = _glow.lerp(glow, minf(delta * 6.0, 1.0))
	for m in _paints:
		m.set_shader_parameter("glow", _glow)
