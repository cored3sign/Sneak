class_name Guard
extends Node3D
## An armed guard: walks a patrol, notices the player by sight and sound, goes to look,
## and shoots. The red shape on the floor shows where a standing player would be seen.
## The model and its movements are Quaternius's SWAT (see models/LICENSES.md).

signal noticed  # something caught this guard's eye or ear
signal spotted  # the player is in the sights
signal fired

enum Mode { PATROL, LOOK, SEARCH, BACK, AIM }

const EYE := 1.62
const REACH := 10.0  # metres
const NARROW := deg_to_rad(32.0)  # half the view
const WIDE := deg_to_rad(65.0)  # the corner of the eye, only close by
const CLOSE := 4.0
const SUSPECT := 0.4  # of 1
const AIM_SECONDS := 0.6
const FAN := 14
const FAN_EVERY := 0.12
const GUN_BONE := "Wrist.R"
const GUN_AT := Vector3(0.0, 0.0011, -0.0003)  # in the palm; the model is a hundred times smaller
const GUN_TURN := Basis(Vector3(0, 0, 1), Vector3(-1, 0, 0), Vector3(0, -1, 0))  # the barrel runs along the fingers

var level: Level
var keen := 1.0  # how fast it notices things
var shows_view := true  # the red light on the floor
var mode := Mode.PATROL
var awareness := 0.0  # 0 to 1
var facing := 0.0  # radians around y; 0 looks north (-z)
var last_seen := Vector3.INF

var _path: PackedVector2Array
var _loop := true
var _start := 0
var _speed := 1.0
var _wait := 1.0
var _next := 0
var _step := 1
var _left := 0.0  # seconds to stand still
var _way := PackedVector2Array()
var _aimed := 0.0
var _look_t := 0.0
var _seen_most := 0.0
var _stride := 0.0
var _moving := 0.0
var _fan_t := 0.0

var _body := Node3D.new()
var _moves: AnimationPlayer
var _playing := ""
var _paints: Array[ShaderMaterial] = []
var _glow_now := Vector3.ONE * 0.6
var _fired_t := 9.0
var _fan := MeshInstance3D.new()
var _fan_mesh := ImmediateMesh.new()
var _boots := AudioStreamPlayer3D.new()
var _voice := AudioStreamPlayer3D.new()

static var _floor_red: StandardMaterial3D


func setup(from: Level, plan: Dictionary) -> Guard:
	level = from
	name = "Guard" + plan.name
	for p: Array in plan.path:
		_path.append(Vector2(p[0], p[1]))
	_loop = plan.loop
	_start = int(plan.start)
	_speed = plan.speed
	_wait = plan.wait
	_fan_t = randf() * FAN_EVERY
	_build()
	reset()
	return self


## Back to the start of the patrol.
func reset() -> void:
	mode = Mode.PATROL
	awareness = 0.0
	last_seen = Vector3.INF
	_step = 1
	_next = _start + 1
	if _next == _path.size():  # from the far end, back the way it comes
		_next = 0 if _loop else _start - 1
		_step = 1 if _loop else -1
	_left = 0.0
	_way.clear()
	position = _lift(_path[_start])
	facing = _toward(_path[_next])
	_body.rotation.y = facing


static func _lift(p: Vector2) -> Vector3:
	return Vector3(p.x, 0, p.y)


func here() -> Vector2:
	return Vector2(position.x, position.z)


func _toward(p: Vector2) -> float:
	var d := p - here()
	return atan2(-d.x, -d.y)


func eye() -> Vector3:
	return position + Vector3(0, EYE, 0)


func ahead() -> Vector3:
	return Vector3(-sin(facing), 0, -cos(facing))


## How fast the player is being noticed, per second.
func sight_of(head: Vector3, crouched: bool) -> float:
	var to := head - eye()
	var flat := Vector3(to.x, 0, to.z)
	var d := flat.length()
	if d > REACH:
		return 0.0
	var angle := ahead().angle_to(flat) if d > 0.01 else 0.0
	var weight := 1.0 if angle < NARROW or d < 0.8 else 0.5 if angle < WIDE and d < CLOSE else 0.0
	if weight == 0.0:
		return 0.0
	var seen := 0.0
	if level.sees(eye(), head):
		seen += 0.55
	if level.sees(eye(), Vector3(head.x, maxf(head.y - 0.45, 0.2), head.z)):
		seen += 0.45
	return keen * seen * weight * lerpf(2.8, 0.4, d / REACH) * (0.75 if crouched else 1.0)


## A noise that carries `radius` metres; half as far through walls.
func hear(at: Vector3, radius: float) -> void:
	if mode == Mode.AIM:
		return
	var d := at.distance_to(position)
	if d > radius or d > radius / 2.0 and not level.sees(eye(), at + Vector3(0, 1.2, 0)):
		return
	last_seen = at
	if mode in [Mode.PATROL, Mode.BACK]:
		noticed.emit()
	awareness = maxf(awareness, 0.3)
	_search()


## Told where to go, as when the alarm sounds.
func send_to(at: Vector3) -> void:
	last_seen = at
	_search()


func update(delta: float, head: Vector3, crouched: bool, hunting: bool) -> void:
	var gain := sight_of(head, crouched) if hunting else 0.0
	if gain > 0.0:
		awareness = minf(awareness + gain * delta, 1.0)
		last_seen = Vector3(head.x, 0, head.z)
	else:
		awareness = maxf(awareness - 0.22 * delta, 0.0)
	_moving = 0.0
	if awareness >= 1.0 and mode != Mode.AIM:
		mode = Mode.AIM
		_aimed = 0.0
		_play(_voice, "spotted")
		spotted.emit()
	match mode:
		Mode.PATROL: _patrol(delta)
		Mode.LOOK: _look(delta)
		Mode.SEARCH:
			if gain > 0.0 and awareness > SUSPECT:
				_turn(_toward(Vector2(last_seen.x, last_seen.z)), delta)
			elif _walk(delta, _speed * 1.45):
				_look_about(delta)
		Mode.BACK:
			_notice()
			if mode == Mode.BACK and _walk(delta, _speed):
				mode = Mode.PATROL
		Mode.AIM:
			_turn(_toward(Vector2(head.x, head.z)), delta * 2.0)
			_aimed += delta
			if _aimed > AIM_SECONDS:
				if hunting and level.sees(eye(), head):
					_play(_voice, "shot")
					_fired_t = 0.0
					fired.emit()
				awareness = 0.7
				_search()
	_animate(delta)
	_fan_t -= delta
	if _fan_t <= 0.0:
		_fan_t = FAN_EVERY
		_draw_fan(head)


func _notice() -> void:
	if awareness > SUSPECT:
		mode = Mode.LOOK
		_look_t = 0.0
		_seen_most = 0.0
		_play(_voice, "alert")
		noticed.emit()


func _patrol(delta: float) -> void:
	_notice()
	if mode != Mode.PATROL:
		return
	if _left > 0.0:
		_left -= delta
		_turn(_toward(_path[_next]), delta * 0.7)
		return
	if _go(_path[_next], _speed, delta):
		_left = _wait
		if _loop:
			_next = (_next + 1) % _path.size()
		else:
			if _next + _step < 0 or _next + _step >= _path.size():
				_step = -_step
			_next += _step


## Stands and stares at where something was.
func _look(delta: float) -> void:
	_look_t += delta
	_seen_most = maxf(_seen_most, awareness)
	_turn(_toward(Vector2(last_seen.x, last_seen.z)), delta)
	if _look_t > 1.6 and awareness < SUSPECT + 0.1 or _look_t > 4.0:
		if _seen_most > 0.55:
			_search()
		else:
			_return()


func _search() -> void:
	_way = level.way(here(), Vector2(last_seen.x, last_seen.z))
	_look_t = 0.0
	mode = Mode.SEARCH


func _look_about(delta: float) -> void:
	_look_t += delta
	facing += sin(_look_t * 1.7) * delta * 1.5
	if _look_t > 4.5:
		_return()


func _return() -> void:
	awareness = minf(awareness, 0.2)
	_way = level.way(here(), _path[_next])
	mode = Mode.BACK


## Follows the way. True once there.
func _walk(delta: float, speed: float) -> bool:
	if _way.is_empty():
		return true
	if _go(_way[0], speed, delta):
		_way.remove_at(0)
	return false


## Goes straight to a spot, turning first. True on arrival.
func _go(to: Vector2, speed: float, delta: float) -> bool:
	var off := to - here()
	if off.length() < 0.06:
		return true
	var want := _toward(to)
	_turn(want, delta)
	if absf(angle_difference(facing, want)) < 0.6:
		var by := off.limit_length(speed * delta)
		position += _lift(by)
		_moving = speed
	return false


func _turn(want: float, delta: float) -> void:
	var d := angle_difference(facing, want)
	if d < 0.05 - PI:  # about-turns always go the same way, as verify.js expects
		d += TAU
	facing += clampf(d, -3.4 * delta, 3.4 * delta)


func _play(player: AudioStreamPlayer3D, which: String) -> void:
	player.stream = Sounds.get_stream(which)
	player.play()


# ------------------------------------------------------------------ looks

func _animate(delta: float) -> void:
	_body.rotation.y = facing
	_fired_t += delta
	var before := _stride
	_stride += _moving * delta * 3.6
	if _moving > 0.0 and floori(before / PI + 0.5) != floori(_stride / PI + 0.5):
		_boots.pitch_scale = randf_range(0.9, 1.08)
		_play(_boots, "boot")
	if _fired_t < 0.5:
		_move("Idle_Gun_Shoot", 1.0)
	elif mode == Mode.AIM:
		_move("Idle_Gun_Pointing", 1.0)
	elif _moving > 0.0:
		_move("Walk", _moving * 0.95)
	elif mode in [Mode.LOOK, Mode.SEARCH]:
		_move("Idle_Gun_Pointing" if awareness > 0.7 else "Idle_Gun", 0.8)
	else:
		_move("Idle_Gun", 0.8)


func _move(which: String, speed: float) -> void:
	_moves.speed_scale = speed
	if which != _playing:
		_playing = which
		_moves.play("CharacterArmature|" + which, 0.22)


## How bright it is where the guard stands.
func light(glow: Vector3, delta := 1.0) -> void:
	_glow_now = _glow_now.lerp(glow, minf(delta * 6.0, 1.0))
	for m in _paints:
		m.set_shader_parameter("glow", _glow_now)


## Where this guard sees a standing person, cut off by walls.
func _draw_fan(head: Vector3) -> void:
	_fan_mesh.clear_surfaces()
	_fan.visible = shows_view and position.distance_to(head) < 16.0
	if not _fan.visible:
		return
	var walls := level.walls_near(position, REACH)
	var from := position + Vector3(0, EYE, 0)
	var a := 0.10 + 0.25 * awareness
	_fan_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var last := Vector3.ZERO
	for i in FAN + 1:
		var turn := facing + lerpf(-NARROW, NARROW, float(i) / FAN)
		var dir := Vector3(-sin(turn), 0, -cos(turn))
		var d := Level.look_along(walls, from, dir, REACH)
		var p := dir * d
		if i > 0:
			_fan_mesh.surface_set_color(Color(0.95, 0.08, 0.03, a * 2.0))
			_fan_mesh.surface_add_vertex(Vector3.ZERO)
			for q: Vector3 in [last, p]:
				_fan_mesh.surface_set_color(Color(0.95, 0.08, 0.03, a * 2.0 * (1.0 - 0.85 * q.length() / REACH)))
				_fan_mesh.surface_add_vertex(q)
		last = p
	_fan_mesh.surface_end()


func _build() -> void:
	if _floor_red == null:
		_floor_red = StandardMaterial3D.new()
		_floor_red.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_floor_red.vertex_color_use_as_albedo = true
		_floor_red.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_floor_red.cull_mode = BaseMaterial3D.CULL_DISABLED
	add_child(_body)
	var model: Node3D = preload("res://models/guard.glb").instantiate()
	model.rotation.y = PI  # it looks south
	_body.add_child(model)
	_moves = model.find_child("AnimationPlayer")
	for which in ["Walk", "Idle_Gun", "Idle_Gun_Pointing"]:
		_moves.get_animation("CharacterArmature|" + which).loop_mode = Animation.LOOP_LINEAR
	var colors := {
		"Swat": Shapes.paint(Color(0.24, 0.27, 0.32), 0.05), "Swat_Black": Shapes.paint(Color(0.09, 0.095, 0.105), 0.12),
		"Skin": Shapes.paint(Color(0.72, 0.55, 0.44), 0.06), "Visor": Shapes.paint(Color(0.85, 0.07, 0.04), 0.4, 0.75),
	}
	for part: MeshInstance3D in model.find_children("*", "MeshInstance3D"):
		for i in part.mesh.get_surface_count():
			part.set_surface_override_material(i, colors[part.mesh.surface_get_material(i).resource_name])
	for c: String in colors:
		_paints.append(colors[c])
	_arm(model.find_children("*", "Skeleton3D")[0], colors["Swat_Black"])
	_move("Idle_Gun", 1.0)
	_moves.seek(randf() * 1.5)
	_fan.mesh = _fan_mesh
	_fan.material_override = _floor_red
	_fan.position.y = 0.015
	_fan.custom_aabb = AABB(Vector3(-REACH, -0.1, -REACH), Vector3(REACH * 2, 0.2, REACH * 2))
	add_child(_fan)
	for player: AudioStreamPlayer3D in [_boots, _voice]:
		player.position.y = 0.1 if player == _boots else 1.6
		player.unit_size = 3.0 if player == _boots else 6.0
		player.max_distance = 18.0 if player == _boots else 40.0
		player.volume_db = 2.0
		add_child(player)


## A pistol in the right hand.
func _arm(skeleton: Skeleton3D, black: Material) -> void:
	var hold := BoneAttachment3D.new()
	hold.bone_name = GUN_BONE
	skeleton.add_child(hold)
	var gun := Node3D.new()
	hold.add_child(gun)
	gun.transform = Transform3D(GUN_TURN.scaled(Vector3.ONE * 0.01), GUN_AT)
	Shapes.block(gun, Vector3(0.028, 0.035, 0.2), black, Vector3(0, 0.05, -0.07), 0.004)
	Shapes.block(gun, Vector3(0.024, 0.02, 0.17), black, Vector3(0, 0.026, -0.055))
	Shapes.block(gun, Vector3(0.026, 0.1, 0.042), black, Vector3(0, -0.015, 0.015))


## Joins rings into a solid with uneven corners. The unevenness is the same every time.
static func stack(rings: Array, sides: int, salt: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = salt
	var points := []
	for r: Array in rings:
		var ring := []
		for i in sides:
			var a := TAU * (i + 0.5 * (points.size() % 2)) / sides
			var k := rng.randf_range(0.88, 1.1)
			ring.append(Vector3(cos(a) * r[1] * k, r[0], sin(a) * r[2] * k + r[3]))
		points.append(ring)
	for j in points.size() - 1:
		for i in sides:
			var n := (i + 1) % sides
			for p: Vector3 in [points[j][i], points[j][n], points[j + 1][i], points[j][n], points[j + 1][n], points[j + 1][i]]:
				st.add_vertex(p)
	for end: int in [0, points.size() - 1]:
		for i in range(1, sides - 1):
			var t := [points[end][0], points[end][i], points[end][i + 1]]
			if end == 0:
				t.reverse()
			for p: Vector3 in t:
				st.add_vertex(p)
	return st.commit()
