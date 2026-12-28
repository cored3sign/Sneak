class_name Watch
extends RefCounted
## What guards do besides walking and looking for the player: they go to see why a light
## went out, who moved the furniture and what's ringing, and now and then they take a
## break. It decides who goes, guard.gd does the going.

signal fixed(what: String)  # a guard stopped a hack

const LOOK := 7.0  # metres, from which they notice that something was moved
const MOVED := 0.9
const SMOKE := 15.0  # seconds

var level: Level
var lights: Lights
var guards: Array[Guard] = []
var lively := true  # takes breaks
var ringing := {}  # hacks: id -> { at, stand, since, guard }

var _t := 0.0
var _rest := {}  # guard -> seconds until the next break
var _talked := 0.0
var _soon := []  # [seconds from now, what to do]


func setup(from: Level, switches: Lights, who: Array[Guard]) -> Watch:
	level = from
	lights = switches
	guards = who
	lights.switched.connect(_on_switched)
	for g in guards:
		_rest[g] = randf_range(35.0, 90.0)
	return self


func reset() -> void:
	_soon.clear()
	for id: String in ringing:
		ringing[id].guard = null


func _on_switched(zone: int, at: Vector3, on: bool, by_player: bool) -> void:
	if not by_player:
		return
	# Whoever stands in that light, or can see into the room, wonders. The nearest goes.
	var best: Guard = null
	for g in guards:
		if not g.is_idle() or g.position.distance_to(at) > 16.0:
			continue
		var inside: bool = lights.building.zone_at(g.here()) == zone
		if (inside or _sees_into(g, zone, at)) and (best == null or g.position.distance_to(at) < best.position.distance_to(at)):
			best = g
	if best == null:
		return
	var s := lights.nearest(zone, best.position)
	if s.is_empty():
		return
	var spot: Vector3 = s.node.position + Vector3(0, 0, s.out * 0.5)
	best.send({
		"at": Vector2(spot.x, spot.z), "look": s.node.position, "stay": 2.6, "hmm": true, "sweep": 1.4, "kind": "light",
		"done": func() -> void:
			if lights.is_on(zone) == on:
				lights.flip(zone, false, s.node.position),
	})


func _sees_into(g: Guard, zone: int, at: Vector3) -> bool:
	if g.ahead().dot((at - g.position).normalized()) < -0.2:
		return false
	var r: Array = level.data.zones[zone].rects[0]
	for p: Vector2 in [Vector2(r[0] + r[2] / 2.0, r[1] + r[3] / 2.0), Vector2(clampf(g.position.x, r[0] + 0.3, r[0] + r[2] - 0.3), clampf(g.position.z, r[1] + 0.3, r[1] + r[3] - 0.3))]:
		if level.sees(g.eye(), Vector3(p.x, 1.6, p.y), true):
			return true
	return level.sees(g.eye(), at + Vector3(0, 0.4, 0), true)


func update(delta: float) -> void:
	_talked -= delta
	for s: Array in _soon.duplicate():
		s[0] -= delta
		if s[0] <= 0.0:
			_soon.erase(s)
			s[1].call()
	for id: String in ringing.keys():
		_answer(id, delta)
	_t -= delta
	if _t > 0.0:
		return
	_t = 0.4
	var moved := level.things.filter(func(t: Thing) -> bool: return t.place.distance_squared_to(t.home) > MOVED * MOVED and t.is_big() and t.blocks() and t.on == null and t.held_by == null)
	for g in guards:
		if not moved.is_empty() and g.is_idle():
			_mind(g, moved)
	if lively:
		_breaks(0.4)


## Furniture isn't where it was.
func _mind(g: Guard, moved: Array[Thing]) -> void:
	for t in moved:
		var to := t.place - g.position
		if to.length() > LOOK or g.ahead().angle_to(Vector3(to.x, 0, to.z)) > 1.0 or not level.sees(g.eye(), t.place + Vector3(0, t.size.y + 0.12, 0)):
			continue
		var stand := t.near(g.here())
		stand += (g.here() - stand).normalized() * 0.55
		var more := []
		for turn: float in [randf_range(0.9, 1.6), randf_range(-1.6, -0.9)]:
			var p := t.flat() + (g.here() - t.flat()).normalized().rotated(turn) * randf_range(1.8, 2.8)
			if not level._in_the_way(p) and level.sees(Vector3(stand.x, 1.6, stand.y), Vector3(p.x, 1.6, p.y), true):
				more.append({"at": p, "look": Vector3(p.x, 0, p.y) + (Vector3(p.x, 0, p.y) - t.place), "stay": 1.8, "sweep": 1.2, "kind": "moved"})
		if g.send({"at": stand, "look": t.place, "stay": 2.2, "hmm": true, "kind": "moved", "next": more}):
			t.home = t.place
			return


# ------------------------------------------------------------------ hacks

## A telephone rings, or the alarm of a door is on. `at` is where, `stand` from where to stop it.
func ring(id: String, at: Vector3, stand: Vector2) -> void:
	ringing[id] = {"at": at, "stand": stand, "since": 0.0, "guard": null}


func _answer(id: String, delta: float) -> void:
	var r: Dictionary = ringing[id]
	r.since += delta
	if r.since > 45.0:
		ringing.erase(id)
		fixed.emit(id)
		return
	if r.guard and r.guard.mode == Guard.Mode.ERRAND and r.guard.errand.get("id", "") == id:
		return
	r.guard = null
	if r.since < 1.2:
		return
	var best: Guard = null
	for g in guards:
		if (g.is_idle() or g.asleep) and g.earshot(r.at, 14.0) >= 1.0 and (best == null or g.position.distance_to(r.at) < best.position.distance_to(r.at)):
			best = g
	if best and best.send({"at": r.stand, "look": r.at, "stay": 2.4, "hmm": not best.asleep, "sweep": 0.15, "kind": "hack", "id": id, "pace": 1.35, "done": func() -> void:
			if ringing.has(id):
				ringing.erase(id)
				fixed.emit(id)}):
		r.guard = best


# ------------------------------------------------------------------ breaks

func _breaks(delta: float) -> void:
	for g in guards:
		_rest[g] = _rest.get(g, 60.0) - delta
		if not g.is_idle() or g.mode != Guard.Mode.PATROL:
			continue
		if _talked <= 0.0:
			for h in guards:
				if h != g and h.is_idle() and h.mode == Guard.Mode.PATROL and h.post.is_empty() and g.post.is_empty() and g.position.distance_to(h.position) < 2.4 and level.sees(g.eye(), h.eye()):
					_talk(g, h)
					return
		if _rest[g] <= 0.0:
			_rest[g] = randf_range(80.0, 150.0)
			if g.post.is_empty() and (randf() < 0.45 or not _restroom(g)):
				_smoke(g)
			elif not g.post.is_empty():
				_restroom(g)


func _talk(g: Guard, h: Guard) -> void:
	_talked = randf_range(50.0, 90.0)
	var seconds := randf_range(8.0, 13.0)
	for pair: Array in [[g, h, 0], [h, g, 1]]:
		var who: Guard = pair[0]
		who.send({"at": who.here(), "look": pair[1].position, "stay": seconds, "sweep": 0.08, "kind": "talk", "here": func() -> void:
			for i in 4:
				_soon.append([0.3 + i * 3.0 + pair[2] * 1.5, func() -> void:
					if who.errand.get("kind", "") == "talk":
						who.utter("mumble%d" % (1 + (i + pair[2] * 2) % 3))])})


func _smoke(g: Guard) -> void:
	g.send({"at": g.here(), "look": g.position + g.ahead(), "stay": SMOKE, "sweep": 0.35, "kind": "smoke", "here": func() -> void:
		g.smoking = true
		g.utter("mumble%d" % randi_range(1, 3), -8.0)})


## Whistles in there. Once it's quiet, they're about to come out.
func _restroom(g: Guard) -> bool:
	var r: Dictionary = level.data.get("restroom", {})
	if r.is_empty() or guards.any(func(h: Guard) -> bool: return h.errand.get("kind", "") == "restroom"):
		return false
	var at := Vector2(r.at[0], r.at[2])
	var way := level.way(g.here(), at)
	var long := 0.0
	for i in way.size() - 1:
		long += way[i].distance_to(way[i + 1])
	if way.is_empty() or long > 40.0:
		return false
	var a := deg_to_rad(r.turn)
	var seconds := randf_range(16.0, 25.0)
	return g.send({"at": at, "look": Vector3(at.x - sin(a), 0, at.y - cos(a)), "stay": seconds + 2.0, "sweep": 0.1, "pace": 1.0, "kind": "restroom", "here": func() -> void:
		g.utter("whistle", 0.0)
		_soon.append([seconds, func() -> void:
			if g.errand.get("kind", "") == "restroom":
				g.utter("")])})
