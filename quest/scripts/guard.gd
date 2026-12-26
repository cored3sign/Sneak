class_name Guard
extends Node3D
## An armed guard: walks a patrol or watches from a chair, notices the player by sight and
## sound, goes to look, and shoots. Watch (watch.gd) sends guards on errands: to a light
## that went out, a telephone, or the restroom. The red shape on the floor shows where a
## standing player would be seen.
## The model and its movements are Quaternius's SWAT (see models/LICENSES.md).

signal noticed  # something caught this guard's eye or ear
signal spotted  # the player is in the sights
signal fired
signal opens(door: String, on: bool)  # a shut door in the way, or one to shut again behind it

enum Mode { PATROL, LOOK, SEARCH, BACK, AIM, ERRAND }

const EYE := 1.62
const SEATED_EYE := 1.22
const REACH := 10.0  # metres
const NARROW := deg_to_rad(32.0)  # half the view
const WIDE := deg_to_rad(65.0)  # the corner of the eye, only close by
const CLOSE := 4.0
const SUSPECT := 0.4  # of 1
const AIM_SECONDS := 0.6
const FAN := 14
const FAN_EVERY := 0.12

var level: Level
var keen := 1.0  # how fast it notices things
var shows_view := true  # the red light on the floor
var mode := Mode.PATROL
var awareness := 0.0  # 0 to 1
var facing := 0.0  # radians around y; 0 looks north (-z)
var last_seen := Vector3.INF
var gloom := 1.0  # less where the player is in the dark
var post := {}  # of someone who doesn't walk: { turn, sits, sweep, every, awake?, asleep? }
var asleep := false
var roams := false  # goes anywhere, instead of keeping to a round
var errand := {}  # see send()
var card := ""  # the color of the keycard on the back pocket
var smoking := false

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
var _at_door := ""  # it opened this one
var _door_t := 0.0
var _waiting := false
var _time := 0.0  # since the start, as verify.js counts it
var _pause := 0.0  # stands and thinks before an errand
var _stay := 0.0
var _around_t := 0.0  # until it looks for another way again
var _snore_t := 0.0
var _puff_t := 0.0

var _body := Node3D.new()
var _moves: AnimationPlayer
var _arms := Arms.new()
var _sit := Sit.new()
var _zs: Array[Label3D] = []
var _pocket: Node3D  # the keycard
var _smoke: Array[MeshInstance3D] = []
var _ember: MeshInstance3D
var _mouth := AudioStreamPlayer3D.new()  # snoring, whistling, mumbling
var looks := {}  # see looks.gd
var _playing := ""
var _paints: Array[ShaderMaterial] = []
var _glow_now := Vector3.ONE * 0.6
var _fired_t := 9.0
var _fan := MeshInstance3D.new()
var _fan_mesh := ImmediateMesh.new()
var _boots := AudioStreamPlayer3D.new()
var _voice := AudioStreamPlayer3D.new()

static var _floor_red: StandardMaterial3D
static var _hands_free := false  # the movements leave the fingers alone


func setup(from: Level, plan: Dictionary) -> Guard:
	level = from
	name = "Guard" + plan.name
	for p: Array in plan.path:
		_path.append(Vector2(p[0], p[1]))
	_loop = plan.loop
	_start = int(plan.start)
	_speed = plan.speed
	_wait = plan.wait
	post = plan.get("post", {})
	_fan_t = randf() * FAN_EVERY
	var n := "ABCD".find(plan.name)
	looks = Looks.pick(level.number * 31 + int(level.size.x * 40.0) + int(level.size.y * 40.0) * 977, maxi(n, 0))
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
	_at_door = ""
	_waiting = false
	_time = 0.0
	errand = {}
	asleep = false
	smoking = false
	_mouth.stop()
	position = _lift(_path[_start])
	facing = _toward(_path[_next]) if post.is_empty() else _watching()
	_sit.seated = 1.0 if post.get("sits", false) else 0.0
	_sit.nod = 0.0
	_body.rotation.y = facing


static func _lift(p: Vector2) -> Vector3:
	return Vector3(p.x, 0, p.y)


func here() -> Vector2:
	return Vector2(position.x, position.z)


func _toward(p: Vector2) -> float:
	var d := p - here()
	return atan2(-d.x, -d.y)


func eye() -> Vector3:
	return position + Vector3(0, SEATED_EYE if is_seated() else EYE, 0)


## In a chair, as long as nothing is the matter.
func is_seated() -> bool:
	return mode == Mode.PATROL and post.get("sits", false)


## Someone at a post looks from side to side.
func _watching() -> float:
	return deg_to_rad(post.turn + post.sweep * sin(_time / post.every * TAU))


func is_idle() -> bool:
	return mode in [Mode.PATROL, Mode.BACK] and not asleep and awareness < 0.2


func ahead() -> Vector3:
	return Vector3(-sin(facing), 0, -cos(facing))


## How fast the player is being noticed, per second. Whoever hides their head isn't seen.
func sight_of(head: Vector3, crouched: bool) -> float:
	if asleep:
		return 0.0
	var to := head - eye()
	var flat := Vector3(to.x, 0, to.z)
	var d := flat.length()
	if d > REACH:
		return 0.0
	var angle := ahead().angle_to(flat) if d > 0.01 else 0.0
	var weight := 1.0 if angle < NARROW or d < 0.8 and angle < 2.0 else 0.5 if angle < WIDE and d < CLOSE else 0.0
	if weight == 0.0:
		return 0.0
	if not level.sees(eye(), head):
		return 0.0
	var seen := 1.0 if level.sees(eye(), Vector3(head.x, maxf(head.y - 0.45, 0.2), head.z)) else 0.55
	return keen * gloom * seen * weight * lerpf(2.8, 0.4, d / REACH) * (0.75 if crouched else 1.0)


## How much of a noise gets here: 1 is just enough to hear it.
func earshot(at: Vector3, radius: float) -> float:
	var share := radius / maxf(at.distance_to(position), 0.01) * (0.45 if asleep else 1.0)
	return share if share < 1.0 or level.sees(eye(), at + Vector3(0, 1.2, 0)) else share / 2.0


## A noise that carries `radius` metres; half as far through walls.
func hear(at: Vector3, radius: float) -> void:
	if mode == Mode.AIM or earshot(at, radius) < 1.0:
		return
	last_seen = at
	if mode in [Mode.PATROL, Mode.BACK, Mode.ERRAND]:
		noticed.emit()
		if asleep:
			_wake()
		else:
			_play(_voice, "hmm")
	awareness = maxf(awareness, 0.3)
	_search()


## Told where to go, as when the alarm sounds.
func send_to(at: Vector3) -> void:
	last_seen = at
	_wake()
	_search()


## Something to do elsewhere: { at: Vector2, look: Vector3, stay: seconds, done?: Callable,
## hmm?: says so and thinks first, here?: Callable on arrival, next?: more of these }.
## False if there's no way.
func send(what: Dictionary) -> bool:
	if mode == Mode.AIM:
		return false
	var way := level.way(here(), what.at)
	if way.is_empty() and here().distance_to(what.at) > 0.5:
		return false
	_wake()
	_way = way
	errand = what
	_pause = 0.9 if what.get("hmm", false) else 0.0
	_stay = what.get("stay", 3.0)
	_look_t = 0.0
	errand.there = false
	if what.get("hmm", false):
		_play(_voice, "hmm")
	mode = Mode.ERRAND
	return true


func _do_errand(delta: float) -> void:
	if _pause > 0.0:
		_pause -= delta
		_turn(_toward(Vector2(errand.look.x, errand.look.z)), delta)
		return
	if not errand.there:
		if _walk(delta, _speed * errand.get("pace", 1.15)):
			errand.there = true
			if errand.has("here"):
				errand.here.call()
		return
	_look_t += delta
	var want := _toward(Vector2(errand.look.x, errand.look.z))
	_turn(want + sin(_look_t * 1.6) * errand.get("sweep", 0.5), delta)
	if _look_t < _stay:
		return
	var was := errand
	errand = {}
	if was.has("done"):
		was.done.call()
	if mode != Mode.ERRAND or not errand.is_empty():
		return
	var more: Array = was.get("next", [])
	while not more.is_empty():
		if send(more.pop_front()):
			errand.next = more
			return
	_return()


## Up with a start.
func _wake() -> void:
	if asleep:
		asleep = false
		_mouth.stop()
		_play(_voice, "snort")
		if _dozing():  # woken too early, so not off again at once
			_time = floorf(_time / (post.awake + post.asleep) + 1.0) * (post.awake + post.asleep)


func update(delta: float, head: Vector3, crouched: bool, hunting: bool) -> void:
	var gain := sight_of(head, crouched) if hunting else 0.0
	if gain > 0.0:
		awareness = minf(awareness + gain * delta, 1.0)
		last_seen = Vector3(head.x, 0, head.z)
	else:
		awareness = maxf(awareness - 0.22 * delta, 0.0)
	_moving = 0.0
	_time += delta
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
		Mode.ERRAND:
			_notice()
			if mode == Mode.ERRAND:
				_do_errand(delta)
		Mode.AIM:
			_turn(_toward(Vector2(head.x, head.z)), delta * 2.0)
			_arms.tilt = clampf(atan2(head.y - 0.15 - 1.42, maxf(Vector2(head.x, head.z).distance_to(here()), 0.6)), -0.5, 0.2)
			_aimed += delta
			if _aimed > AIM_SECONDS:
				if hunting and level.sees(eye(), head):
					_play(_voice, "shot")
					_fired_t = 0.0
					fired.emit()
				awareness = 0.7
				_search()
	if mode != Mode.ERRAND and not errand.is_empty():
		errand = {}
	if mode != Mode.ERRAND or not errand.get("there", false):
		smoking = false
		if not asleep:
			_mouth.stop()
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
	if not post.is_empty():
		_sit_and_watch(delta)
		return
	if roams:
		_wander(delta)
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


func _dozing() -> bool:
	return post.has("asleep") and fmod(_time, post.awake + post.asleep) > post.awake


func _sit_and_watch(delta: float) -> void:
	_turn(_watching(), delta)
	var off := _dozing()
	if asleep and not off:
		_wake()
	elif off and not asleep and awareness < 0.1:
		asleep = true
		_snore_t = 1.5


## Anywhere that isn't locked, by way of the corridors.
func _wander(delta: float) -> void:
	if _left > 0.0:
		_left -= delta
		facing += sin(_left * 1.9) * delta * 0.7
		return
	if not _walk(delta, _speed):
		return
	_left = randf_range(1.0, 3.5)
	var to := level.somewhere()
	if to != Vector2.INF:
		_way = level.way(here(), to)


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
	if roams and post.is_empty():
		_way.clear()
		_left = 0.5
		mode = Mode.PATROL
		return
	_way = level.way(here(), _path[_next if post.is_empty() else 0])
	if not post.is_empty():
		_way.append(_path[0])  # the chair itself is in the way of the way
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
	if absf(angle_difference(facing, want)) < 0.6 and not _door_ahead(off, delta):
		if level.heavy_ahead(here(), off.normalized()):
			_go_round(to, delta)
			return false
		var by := off.limit_length(speed * delta)
		position += _lift(by)
		_moving = speed
		level.shove(here(), 0.25, delta, true)  # chairs and such give way
	return false


## Somebody put a cabinet in the way.
func _go_round(to: Vector2, delta: float) -> void:
	_around_t -= delta
	if _around_t > 0.0:
		return
	_around_t = 1.0
	if here().distance_to(to) < 1.1:  # it stands right there, so this will do
		if mode == Mode.PATROL and post.is_empty() and not roams:
			_left = _wait
			_next = (_next + 1) % _path.size() if _loop else clampi(_next + (_step if _next + _step >= 0 and _next + _step < _path.size() else -_step), 0, _path.size() - 1)
		else:
			_way.clear()
		return
	var last := _way[-1] if not _way.is_empty() and mode != Mode.PATROL or roams and not _way.is_empty() else to
	_way = level.way(here(), last)
	if mode == Mode.PATROL and not roams:
		mode = Mode.BACK


## Opens a shut door on its way, and shuts it again behind it. True while it has to wait.
func _door_ahead(off: Vector2, delta: float) -> bool:
	_door_t -= delta
	if _at_door != "" and here().distance_to(level.hinges(_at_door).rect.get_center()) > 1.3:
		opens.emit(_at_door, false)
		_at_door = ""
	if _door_t > 0.0:
		return _waiting
	_door_t = 0.1
	var id := level.shut_door_between(here(), here() + off.limit_length(0.8))
	_waiting = id != ""
	if _waiting:
		_at_door = id
		opens.emit(id, true)
	return _waiting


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
	_doze(delta)
	var before := _stride
	_stride += _moving * delta * 3.6
	if _moving > 0.0 and floori(before / PI + 0.5) != floori(_stride / PI + 0.5):
		_boots.pitch_scale = randf_range(0.9, 1.08)
		_play(_boots, "boot")
	var aims := mode == Mode.AIM or _fired_t < 0.5 or mode in [Mode.LOOK, Mode.SEARCH] and awareness > 0.7
	_arms.raised = move_toward(_arms.raised, 1.0 if aims else 0.0, delta * 4.5)
	_arms.kick = maxf(1.0 - _fired_t * 6.0, 0.0)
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


## In and out of the chair and of sleep, and what else can be seen and heard of a break.
func _doze(delta: float) -> void:
	_sit.seated = move_toward(_sit.seated, 1.0 if is_seated() else 0.0, delta * 2.2)
	_sit.nod = move_toward(_sit.nod, 1.0 if asleep else 0.0, delta * (0.9 if asleep else 7.0))
	_sit.breathe(delta)
	_arms.sunk = _sit.drop
	if asleep:
		_snore_t -= delta
		if _snore_t <= 0.0:
			_snore_t = 3.6
			_mouth.volume_db = -9.0
			_play(_mouth, "snore")
	for i in _zs.size():
		var z := _zs[i]
		z.visible = _sit.nod > 0.9
		if z.visible:
			var t := fposmod(_time * 0.28 + i / 3.0, 1.0)
			z.position = Vector3(0.12 + sin(t * 5.0 + i) * 0.05, 1.42 + t * 0.55, 0)
			z.modulate.a = sin(t * PI)
			z.pixel_size = 0.0011 + t * 0.0013
	if _pocket:
		var lap := _sit.seated * _sit.nod
		_pocket.position = Vector3(0.12, 0.96 - _sit.drop, 0.155 * looks.get("wide", 1.0)).lerp(Vector3(0.09, 0.66, -0.27), lap)
		_pocket.basis = Basis(Quaternion(Vector3.RIGHT, 0.12).slerp(Quaternion(Vector3.RIGHT, -PI / 2.0), lap))
	if smoking and _ember == null:
		_light_up()
	if _ember:
		_ember.visible = smoking
		_puff_t += delta
		for i in _smoke.size():
			var t := fposmod(_puff_t * 0.35 + float(i) / _smoke.size(), 1.0)
			_smoke[i].visible = smoking
			_smoke[i].position = Vector3(0.02 + sin(t * 4.0 + i) * 0.04, 1.6 + t * 0.7, -0.24 - t * 0.06)
			_smoke[i].scale = Vector3.ONE * (0.25 + t)
			(_smoke[i].material_override as StandardMaterial3D).albedo_color.a = 0.5 * (1.0 - t) * minf(t * 8.0, 1.0)


func _light_up() -> void:
	_ember = Shapes.boxes(_body, [[Vector3(0.007, 0.007, 0.05), Vector3(0.015, 1.585, -0.185), Vector3.ZERO, Color(0.9, 0.9, 0.86)], [Vector3(0.008, 0.008, 0.008), Vector3(0.015, 1.585, -0.214), Vector3.ZERO, Color(1.0, 0.35, 0.06)]], Shapes.paint(Color.WHITE, 0.0, 0.9))
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * 0.16
	var haze := StandardMaterial3D.new()
	haze.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	haze.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	haze.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	haze.billboard_keep_scale = true
	haze.albedo_color = Color(0.72, 0.74, 0.76, 0.4)
	var spot := GradientTexture2D.new()
	spot.width = 32
	spot.height = 32
	spot.fill = GradientTexture2D.FILL_RADIAL
	spot.fill_from = Vector2(0.5, 0.5)
	spot.fill_to = Vector2(1.0, 0.5)
	spot.gradient = Gradient.new()
	spot.gradient.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	haze.albedo_texture = spot
	for i in 4:
		_smoke.append(Shapes.put(_body, quad, haze.duplicate()))


## Whistles, mumbles, or stops.
func utter(which: String, volume := -4.0) -> void:
	if which == "":
		_mouth.stop()
	else:
		_mouth.volume_db = volume
		_play(_mouth, which)


func is_uttering() -> bool:
	return _mouth.playing


## Hangs a keycard on the back pocket. Gives the handle to take it by.
func carry(color: String) -> Grip:
	card = color
	var g := Grip.new().setup(Vector3(0.09, 0.12, 0.09))
	_pocket = g
	var hang := Models.make({"k": "card", "color": color})
	hang.rotation.x = PI / 2.0  # to be read from behind
	g.add_child(hang)
	Shapes.boxes(g, [[Vector3(0.012, 0.03, 0.004), Vector3(0, 0.044, 0)]], Shapes.paint(Color(0.6, 0.62, 0.63), 0.5))
	_body.add_child(g)
	_doze(0.0)
	return g


func drop_card() -> void:
	card = ""
	if _pocket:
		_pocket.queue_free()
		_pocket = null


## How bright it is where the guard stands.
func light(glow: Vector3, delta := 1.0) -> void:
	_glow_now = _glow_now.lerp(glow, minf(delta * 6.0, 1.0))
	for m in _paints:
		m.set_shader_parameter("glow", _glow_now)
	if _pocket:
		Models.light(_pocket, _glow_now * 0.9 + Vector3.ONE * 0.12)


## Where this guard sees a standing person, cut off by walls.
func _draw_fan(head: Vector3) -> void:
	_fan_mesh.clear_surfaces()
	_fan.visible = shows_view and not asleep and position.distance_to(head) < 16.0
	if not _fan.visible:
		return
	var walls := level.walls_near(position, REACH)
	var leaves := level.leaves_near(position, REACH)
	var from := eye()
	var a := 0.10 + 0.25 * awareness
	_fan_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var last := Vector3.ZERO
	for i in FAN + 1:
		var turn := facing + lerpf(-NARROW, NARROW, float(i) / FAN)
		var dir := Vector3(-sin(turn), 0, -cos(turn))
		var d := Level.look_along(walls, from, dir, REACH, leaves)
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
	Looks.shape(model, looks.build)
	model.scale = Vector3.ONE * looks.tall
	_moves = model.find_child("AnimationPlayer")
	if not _hands_free:
		_hands_free = true
		for which in _moves.get_animation_list():
			var a := _moves.get_animation(which)
			for i in range(a.get_track_count() - 1, -1, -1):
				var bone := String(a.track_get_path(i).get_concatenated_subnames())
				if ["Index", "Middle", "Ring", "Pinky", "Thumb"].any(func(f: String) -> bool: return bone.begins_with(f)):
					a.remove_track(i)
	for which in ["Walk", "Idle_Gun", "Idle_Gun_Pointing"]:
		_moves.get_animation("CharacterArmature|" + which).loop_mode = Animation.LOOP_LINEAR
	var colors := {
		"Swat": Shapes.paint(looks.clothes[0], 0.05), "Swat_Black": Shapes.paint(looks.clothes[1], 0.12),
		"Skin": Shapes.paint(looks.skin, 0.06), "Visor": Shapes.paint(Color(0.85, 0.07, 0.04), 0.4, 0.75),
		"Gun": Shapes.paint(Color.WHITE, 0.25),
	}
	for part: MeshInstance3D in model.find_children("*", "MeshInstance3D"):
		for i in part.mesh.get_surface_count():
			part.set_surface_override_material(i, colors[part.mesh.surface_get_material(i).resource_name])
	for c: String in colors:
		_paints.append(colors[c])
	var seen := VisibleOnScreenNotifier3D.new()  # nobody misses the arms of a guard out of view
	seen.aabb = AABB(Vector3(-0.9, 0, -0.9), Vector3(1.8, 2.0, 1.8))
	add_child(seen)
	seen.screen_entered.connect(func() -> void: _arms.active = true)
	seen.screen_exited.connect(func() -> void: _arms.active = false)
	_sit.setup(model.find_children("*", "Skeleton3D")[0], _body)
	if post.has("asleep"):
		for i in 3:
			var z := Label3D.new()
			z.text = "Z" if i == 0 else "z"
			z.font_size = 96
			z.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			z.modulate = Color(0.8, 0.9, 1.0)
			z.outline_modulate = Color(0.1, 0.15, 0.25, 0.6)
			z.visible = false
			_body.add_child(z)
			_zs.append(z)
	_arms.setup(model.find_children("*", "Skeleton3D")[0], _body, looks.gun, colors["Gun"])
	_move("Idle_Gun", 1.0)
	_moves.seek(randf() * 1.5)
	_fan.mesh = _fan_mesh
	_fan.material_override = _floor_red
	_fan.position.y = 0.015
	_fan.custom_aabb = AABB(Vector3(-REACH, -0.1, -REACH), Vector3(REACH * 2, 0.2, REACH * 2))
	add_child(_fan)
	for player: AudioStreamPlayer3D in [_boots, _voice, _mouth]:
		player.position.y = 0.1 if player == _boots else 1.6
		player.unit_size = 3.0 if player == _boots else 6.0
		player.max_distance = 14.0 if player == _boots else 18.0 if player == _mouth else 40.0
		player.volume_db = -5.0 if player == _boots else 2.0
		add_child(player)


## Joins rings into a solid with uneven corners. The unevenness is the same every time.
static func stack(rings: Array, sides: int, salt: int, even := false) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = salt
	var points := []
	for r: Array in rings:
		var ring := []
		for i in sides:
			var a := TAU * (i + 0.5 * (points.size() % 2)) / sides
			var k := 1.0 if even else rng.randf_range(0.88, 1.1)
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
