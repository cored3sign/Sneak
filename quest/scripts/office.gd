class_name Office
extends Node3D
## What the office does by itself: screens with a wallpaper or a glitch, a lamp that's
## going, music from the ceiling in some rooms, and telephones and door alarms that the
## phones have set off.

const MUSIC := ["Lobby", "Break room", "Meeting room"]
const DIP := 0.38  # how much of the light goes, at most; and never more than twice a second

var level: Level
var building: Building
var bad := -1  # the zone with the bad lamp

var _screens := MultiMeshInstance3D.new()
var _music: Array[Dictionary] = []  # { player, rect, zone }
var _hum := AudioStreamPlayer3D.new()
var _next := 3.0
var _dips := []  # seconds from now, and how deep
var _off := 0.0
var _rings := {}  # hack -> { node, lamp, player }
var _t := 0.0
var _listen := 0.0


func setup(from: Level, rooms: Building) -> Office:
	level = from
	building = rooms
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([level.number, level.size])
	_show_screens(rng)
	var zones: Array = level.data.get("zones", [])
	var lit := range(zones.size()).filter(func(z: int) -> bool: return int(zones[z].lamps) in [1, 2] and not String(zones[z].id).begins_with("hall"))
	if not lit.is_empty():
		bad = lit[rng.randi() % lit.size()]
		var r: Array = zones[bad].rects[0]
		_hum.position = Vector3(r[0] + r[2] / 2.0, level.height - 0.1, r[1] + r[3] / 2.0)
		_hum.stream = Sounds.get_stream("buzz")
		_hum.volume_db = -20.0
		_hum.unit_size = 2.0
		_hum.max_distance = 7.0
		add_child(_hum)
	var played := 0
	for name: String in MUSIC:
		for r: Dictionary in level.data.rooms:
			if r.get("name", "") == name and played < 2:
				played += 1
				var p := AudioStreamPlayer3D.new()
				p.position = Vector3(r.r[0] + r.r[2] / 2.0, level.height - 0.1, r.r[1] + r.r[3] / 2.0)
				p.stream = Sounds.get_stream("muzak")
				p.unit_size = 5.0
				p.max_distance = 13.0
				p.volume_db = -60.0
				add_child(p)
				_music.append({"player": p, "zone": building.zone_at(Vector2(p.position.x, p.position.z))})
	return self


func _show_screens(rng: RandomNumberGenerator) -> void:
	var list: Array = level.data.get("screens", [])
	if list.is_empty():
		return
	var quad := QuadMesh.new()
	quad.size = Vector2(0.55, 0.31)
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/screen.gdshader")
	quad.material = m
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_custom_data = true
	multi.mesh = quad
	multi.instance_count = list.size()
	for i in list.size():
		multi.set_instance_transform(i, Transform3D(Basis(Vector3.UP, list[i].turn), Level.to_place(list[i].at)))
		multi.set_instance_custom_data(i, Color(rng.randi() % 4, rng.randf(), 1.0 if list[i].kind == "glitch" else 0.0, 0))
	_screens.multimesh = multi
	add_child(_screens)


## Starts and stops with the floor.
func play(on: bool) -> void:
	for m in _music:
		m.player.playing = on
		m.loud = -60.0
		m.want = -60.0
	if _hum.stream:
		_hum.playing = on


func update(delta: float, head: Vector3) -> void:
	_t += delta
	_listen -= delta
	if _listen <= 0.0:
		_listen = 0.25
		var zone := building.zone_at(Vector2(head.x, head.z))
		for m in _music:  # doors and walls take most of it
			m.want = -9.0 if m.zone == zone else -21.0 if level.sees(head, m.player.position - Vector3(0, 0.3, 0), true) else -28.0
	for m in _music:
		m.loud = lerpf(m.loud, m.want, minf(delta * 2.5, 1.0))
		m.player.volume_db = m.loud
	_flicker(delta)
	for id: String in _rings:
		var on := fmod(_t, 0.6) < 0.3
		(_rings[id].lamp as ShaderMaterial).set_shader_parameter("alight", 1.0 if on else 0.15)


## Now and then it dips once or twice, then burns on.
func _flicker(delta: float) -> void:
	if bad < 0:
		return
	_next -= delta
	if _next <= 0.0:
		_next = randf_range(2.0, 7.0)
		_dips.clear()
		var at := 0.0
		for i in randi_range(1, 3):
			_dips.append([at, randf_range(0.5, 1.0)])
			at += randf_range(0.5, 0.9)
	var want := 0.0
	for d: Array in _dips:
		d[0] -= delta
		if d[0] < 0.0 and d[0] > -0.16:
			want = d[1] * DIP
	var now := 0.0 if building.is_dark(bad) else move_toward(_off, want, delta * 6.0)
	if now != _off:
		_off = now
		building.flicker(bad, _off)
		_hum.volume_db = -60.0 if building.is_dark(bad) else -20.0 + _off * 22.0


# ------------------------------------------------------------------ what the phones set off

## The telephone or door that a hack is about: { at, stand }, or {} if it isn't here.
func spot(id: String) -> Dictionary:
	for p: Dictionary in level.data.get("phones", []):
		if p.id == id:
			var a := deg_to_rad(p.turn)
			return {"at": Level.to_place(p.at) + Vector3(0, 0.06, 0), "stand": Vector2(p.at[0], p.at[2]) + Vector2(sin(a), cos(a)) * 0.85, "phone": true}
	var d := level.door(id)
	if d.is_empty():
		return {}
	var into: float = level.hinges(id).into
	return {"at": Vector3(d.x, 2.24, d.z - into * 0.1), "stand": Vector2(d.x, d.z - into * 0.75), "phone": false}


func ring(id: String, about: Dictionary) -> void:
	if _rings.has(id):
		return
	var node := Node3D.new()
	node.position = about.at
	add_child(node)
	var lamp := Shapes.paint(Color(1.0, 0.18, 0.08), 0.4, 1.0)
	Shapes.block(node, Vector3(0.022, 0.012, 0.022) if about.phone else Vector3(0.12, 0.05, 0.05), lamp)
	var p := AudioStreamPlayer3D.new()
	p.stream = Sounds.get_stream("ring" if about.phone else "beeper")
	p.unit_size = 5.0
	p.max_distance = 28.0
	p.volume_db = -2.0
	node.add_child(p)
	p.play()
	_rings[id] = {"node": node, "lamp": lamp}


func stop(id: String) -> void:
	if _rings.has(id):
		_rings[id].node.queue_free()
		_rings.erase(id)
