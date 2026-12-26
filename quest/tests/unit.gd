extends SceneTree
## Checks the building, sight, hearing, patrols, hands and grips, without a headset.
## FLOOR is a folder that tools/sample-floor.mjs has filled.

var failed := 0
var strolled := 0


func check(ok: bool, what: String) -> void:
	failed += 0 if ok else 1
	print("%s %s" % ["ok  " if ok else "FAIL", what])


func _initialize() -> void:
	run.call_deferred()


func read(file: String) -> Variant:
	return JSON.parse_string(FileAccess.get_file_as_string(OS.get_environment("FLOOR").path_join(file)))


func run() -> void:
	simple()
	hearing_and_sight()
	stairs()
	var floors: Array = read("mission.json").floors
	var routes: Array = read("routes.json")
	check(floors.map(func(f: Dictionary) -> int: return f.guards.size()) == [4, 4, 4], "every floor can have four guards")
	for i in floors.size():
		proof(floors[i], routes[i])
	check(strolled > 0, "which is no way through the building")
	await hands()
	print("END")
	quit(1 if failed else 0)


## Two rooms with a door between them, and half a wall.
func small() -> Level:
	return Level.new({
		"size": [20, 10], "height": 2.8, "doorHeight": 2.1, "rooms": [{"id": "1", "r": [0, 0, 20, 5]}, {"id": "2", "r": [0, 5, 20, 5]}],
		"doors": [{"id": "d", "x": 3.0, "z": 5.0, "w": 1.0, "axis": "x"}],
		"boxes": [
			{"k": "wall", "solid": true, "b": [0, 0, 4.92, 2.5, 2.8, 5.08]}, {"k": "wall", "solid": true, "b": [3.5, 0, 4.92, 20, 2.8, 5.08]},
			{"k": "lintel", "b": [2.5, 2.1, 4.92, 3.5, 2.8, 5.08]}, {"k": "wall", "solid": true, "b": [-0.08, 0, 0, 0.08, 2.8, 10]},
			{"k": "partition", "solid": true, "b": [10, 0, 8, 14, 1.35, 8.06]},
		],
	})


func server_address() -> void:
	Servers.path = "user://test-server.cfg"
	Servers.forget()
	check(Servers.saved() == "" and Servers.current() == Servers.built_in(), "no server is saved at first")
	Servers.save("wss://a.example.com")
	check(Servers.current() == "wss://a.example.com", "a typed one is remembered, and comes first")
	Servers.forget()
	check(Servers.saved() == "", "and can be forgotten")


func simple() -> void:
	check(Servers.clean(" https://Sneak.example.workers.dev/\n") == "wss://sneak.example.workers.dev", "reads the internet server's address")
	server_address()
	check(Servers.clean("") == "" and Servers.clean("http://192.168.1.2:80") == "" and Servers.clean("a b.com") == "", "and nothing that isn't one")
	var level := small()
	level.set_door("d", true)
	var p := level.slide(Vector2(0.1, 2.0), 0.22)
	check(p.x > 0.29 and absf(p.y - 2.0) < 0.01, "a wall pushes the player back")
	check(level.slide(Vector2(3, 4.85), 0.22).y < 4.8, "a shut door too")
	check(level.slide(Vector2(6, 2.5), 0.22) == Vector2(6, 2.5), "open floor doesn't")
	check(level.way(Vector2(6, 2), Vector2(6, 8)).is_empty(), "there's no way through a shut door")
	check(not level.sees(Vector3(3, 1.6, 3), Vector3(3, 1.6, 7)), "nor a view")
	check(level.land(Vector2(3, 3.5), Vector2(3, 6.5), 0.22).y < 4.8, "nor a jump")
	level.set_door("d", false)
	check(not level.way(Vector2(6, 2), Vector2(6, 8)).is_empty() and level.sees(Vector3(3, 1.6, 3), Vector3(3, 1.6, 7)) and level.land(Vector2(3, 3.5), Vector2(3, 6.5), 0.22).y > 6.0, "once it's open there are all three")
	check(level.land(Vector2(8, 3), Vector2(8, 6), 0.22).y < 4.8, "nobody jumps through a wall")
	check(level.land(Vector2(12, 7), Vector2(12, 9.5), 0.22).y < 7.9, "nor a cubicle wall")
	check(level.sees(Vector3(12, 1.62, 6), Vector3(12, 1.6, 9)) and not level.sees(Vector3(12, 1.62, 6), Vector3(12, 0.95, 8.4)), "which hides someone crouching, not standing")


## Down one flight, round, and down the other, and never through anything.
func stairs() -> void:
	for out: String in ["n", "s"]:
		var plan := {
			"number": 2, "size": [12, 6], "height": 2.8, "doorHeight": 2.1, "rooms": [{"id": "1", "r": [0, 0, 12, 6]}], "doors": [], "boxes": [], "stairs": {},
		}
		var z := 0.0 if out == "n" else 6.0
		plan.doors.append({"id": "exit", "x": 6.0, "z": z, "w": 1.05, "axis": "x"})
		for b: Array in [[0, 5.475], [6.525, 12]]:
			plan.boxes.append({"k": "wall", "solid": true, "b": [b[0], 0, z - 0.08, b[1], 2.8, z + 0.08]})
		plan.stairs.down = {"x": 6.0, "z": z, "out": out}
		var level := Level.new(plan)
		level.set_door("exit", true)
		var w := Walker.new()
		var s := level.stairs_at("exit")
		var p := [s.world(Vector2(0, -1))]
		var go := func(u: float, v: float) -> bool:
			var to := s.world(Vector2(u, v))
			for i in 400:
				p[0] = w.go(level, p[0].move_toward(to, 0.02))
			return p[0].distance_to(to) < 0.03
		check(not go.call(0, 1) and w.stairs == null, "%s: the shut door keeps one off the stairs" % out)
		level.set_door("exit", false)
		check(go.call(0, 0.9) and w.stairs == s and absf(w.ground) < 0.01, "the open one doesn't")
		check(not go.call(0.7, 2.5) and w.ground > -0.3, "there's no way down the wrong side")
		go.call(0, 0.9)
		var jump := w.land(level, p[0], s.world(Vector2(0.7, 3.5)))
		check(jump.ground > -0.5, "nor a jump")
		go.call(-0.7, 0.9)
		check(go.call(-0.7, 2.7) and absf(w.ground + 0.81) < 0.1, "halfway down the first flight, at %.2f m" % w.ground)
		check(not go.call(0.7, 2.7) and w.stairs == s, "not through the wall between")
		check(go.call(-0.7, 4.5) and go.call(0.7, 4.5) and absf(w.ground + 1.65) < 0.01, "round the turn")
		check(go.call(0.7, 0.9) and absf(w.ground + 3.3) < 0.01, "and down to the next floor")
		check(not go.call(-0.7, 2.7) and absf(w.ground + 3.3) < 0.01 and not go.call(0, -1), "where the way further down is blocked, and the door shut")
		go.call(0.7, 1.0)
		jump = w.land(level, p[0], s.world(Vector2(0.7, 4.4)))
		check(absf(jump.ground + 1.65) < 0.01, "a jump back up a flight works too")


func hearing_and_sight() -> void:
	var level := small()
	var back := Guard.new().setup(level, {"name": "U", "path": [[1.0, 1.0], [1.0, 3.0], [9.0, 3.0]], "loop": false, "start": 2, "speed": 1.0, "wait": 1.0})
	root.add_child(back)
	var straight := true
	for i in 72 * 30:
		back.update(1.0 / 72.0, Vector3(4, 1.6, 9), false, false)
		straight = straight and (absf(back.position.z - 3.0) < 0.1 or absf(back.position.x - 1.0) < 0.1)
	check(straight, "a guard who starts at the far end keeps to the patrol")
	back.free()
	var guard := Guard.new().setup(level, {"name": "T", "path": [[5.0, 6.5], [17.0, 6.5]], "loop": false, "start": 0, "speed": 1.0, "wait": 1.0})
	root.add_child(guard)
	var nobody := Vector3(4, 1.6, 2)
	guard.update(0.01, nobody, false, true)
	check(guard.sight_of(Vector3(9, 1.6, 6.5), false) > guard.sight_of(Vector3(13, 1.6, 6.5), false), "closer is easier to see")
	check(guard.sight_of(Vector3(15.8, 1.6, 6.5), false) == 0.0, "too far to see")
	check(guard.sight_of(Vector3(2, 1.6, 6.5), false) == 0.0, "a guard has no eyes in the back")
	var fired := [0]
	guard.fired.connect(func() -> void: fired[0] += 1)
	for i in 72 * 40:
		guard.update(1.0 / 72.0, nobody, false, true)
	check(guard.mode == Guard.Mode.PATROL and absf(guard.position.z - 6.5) < 0.05 and fired[0] == 0, "patrols, minding its own business")
	guard.reset()
	for i in 72:
		guard.update(1.0 / 72.0, Vector3(12.5, 1.6, 6.5), false, true)
	check(fired[0] == 0 and guard.awareness > 0.1, "a second in the distance is noticed, not shot")
	guard.reset()
	var t := 0.0
	while fired[0] == 0 and t < 6.0:
		t += 1.0 / 72.0
		guard.update(1.0 / 72.0, Vector3(8.5, 1.6, 6.5), false, true)
	check(t > 0.8 and t < 2.5, "standing in front of a guard gets one shot after %.1f s" % t)
	guard.reset()
	var usual := guard.sight_of(Vector3(9, 1.6, 6.5), false)
	guard.keen = 1.6
	check(usual > 0.0 and is_equal_approx(guard.sight_of(Vector3(9, 1.6, 6.5), false), usual * 1.6) and guard.sight_of(Vector3(15.8, 1.6, 6.5), false) == 0.0, "sharp guards notice sooner, but see no further")
	guard.keen = 1.0
	guard.reset()
	guard.hear(Vector3(7, 0, 9), 1.0)
	check(guard.mode == Guard.Mode.PATROL, "a quiet step isn't heard")
	guard.hear(Vector3(5.2, 0, 9), 8.0)
	check(guard.mode == Guard.Mode.SEARCH, "a loud one is looked into")
	var nearest := INF
	for i in 72 * 40:
		guard.update(1.0 / 72.0, nobody, false, true)
		nearest = minf(nearest, guard.position.distance_to(Vector3(5.2, 0, 9)))
	check(nearest < 1.0 and guard.mode == Guard.Mode.PATROL, "goes there, finds nothing, and returns to the patrol")
	guard.free()


## The server says a floor can be won unseen, and by which way. Goes that way, past the
## real guards. Then strolls straight through, which mustn't work.
func proof(mission: Dictionary, route: Dictionary) -> void:
	var level := Level.new(mission)
	for d: Dictionary in level.data.doors:
		if d.has("id"):
			level.set_door(d.id, true)
	var spot := {}
	for g: Dictionary in mission.gadgets:
		spot[g.type] = Vector2(g.at[0], g.at[2]) + Vector2.from_angle(PI / 2.0 - deg_to_rad(g.turn)) * 0.6
	var spawn := Vector2(mission.spawn.at[0], mission.spawn.at[2])
	check(level.way(spawn, spot.alarm).is_empty() or level.room_at(spot.alarm) == "", "floor %d: the alarm is out of reach at first" % level.number)
	spawn = Vector2(route.walk[0][0], route.walk[0][1])
	var guards: Array[Guard] = []
	var shots := [0]
	for plan: Dictionary in mission.guards:
		var g := Guard.new().setup(level, plan)
		g.fired.connect(func() -> void: shots[0] += 1)
		root.add_child(g)
		guards.append(g)
	var walk: Array = route.walk
	var opens: Array = route.opens
	var dt: float = route.dt
	var parts := int(route.parts)  # the same steps as the server took, so that the patrols agree
	var most := 0.0
	var when := ""
	var spent := 0
	var frames := 0
	for n in walk.size() - 1:
		while not opens.is_empty() and opens[0][0] <= n:
			level.set_door(opens.pop_front()[1], false)
		for i in parts:
			var p := Vector2(walk[n][0], walk[n][1]).lerp(Vector2(walk[n + 1][0], walk[n + 1][1]), float(i) / parts)
			var before := Time.get_ticks_usec()
			for g in guards:
				g.update(dt / parts, Vector3(p.x, 1.15, p.y), true, true)
				if g.awareness > most:
					most = g.awareness
					when = "%s at step %d, %.1f m away" % [g.name, n, g.position.distance_to(Vector3(p.x, 0, p.y))]
			spent += Time.get_ticks_usec() - before
			frames += 1
	check(shots[0] == 0 and most < 1.0, "the server's way past %d guards works, %.0f s without being caught (noticed %d%% at most, by %s)" % [guards.size(), walk.size() * dt, most * 100, when])
	check(level.way(spawn, spot.alarm).size() > 0, "and every door on it is open by then")
	print("ok   the guards take %.2f ms a frame here" % (spent / 1000.0 / frames))
	for g in guards:
		g.reset()
	var stops: Array[Vector2] = [spawn]
	for g: Dictionary in mission.gadgets:
		if g.type in ["card", "alarm"]:
			stops.append(Vector2(g.at[0], g.at[2]))
	for s in stops.size() - 1:
		var at := stops[s]
		for corner in level.way(at, stops[s + 1]):
			while at.distance_to(corner) > 0.05:
				at = at.move_toward(corner, 1.9 / 45.0)
				for g in guards:
					g.update(1.0 / 45.0, Vector3(at.x, 1.6, at.y), false, true)
	print("ok   strolling through standing up gets one shot %d times" % shots[0])
	strolled += shots[0]
	for g in guards:
		g.free()


## Each part of the hand moves by itself, and takes hold of things.
func hands() -> void:
	for side: String in ["left", "right"]:
		var h := Hand.new().setup(side)
		h.simulated = true
		root.add_child(h)
		await process_frame
		var pose := func(pull: float, squeeze: float, touching: bool, thumb: bool) -> Array:
			h.pull = pull
			h.squeeze = squeeze
			h.on_trigger = touching
			h.thumb_down = thumb
			h.update(1.0)
			return h.tips.duplicate()
		var open: Array = pose.call(0.0, 0.0, false, false)
		var moved := func(now: Array) -> Array:
			return range(5).filter(func(i: int) -> bool: return now[i].distance_to(open[i]) > 0.01)
		check(moved.call(pose.call(0.0, 0.0, false, true)) == [0], "%s hand: a touched button lowers only the thumb" % side)
		check(moved.call(pose.call(0.0, 0.0, true, false)) == [1], "a touched trigger bends only the index finger")
		check(moved.call(pose.call(0.0, 1.0, false, false)) == [2, 3, 4], "the grip closes only the other three")
		pose.call(1.0, 0.0, true, true)
		check(h.tips[0].distance_to(h.tips[1]) < 0.02 and h.pinching and not h.gripping, "the trigger brings thumb and index together")
		pose.call(0.0, 1.0, false, false)
		var ahead := h.aim.global_transform.affine_inverse() * h.tips[1]
		check(ahead.z < -0.03 and absf(ahead.x) < 0.03 and h.gripping and not h.pinching, "a fist with a lifted finger points ahead")
		var g := Grip.new().setup(Vector3.ONE * 0.04)
		root.add_child(g)
		g.global_position = h.pinch_at + Vector3(0.03, 0, 0)
		check(absf(g.away(h.pinch_at) - 0.01) < 0.002, "knows how far a thing is")
		g.take(h)
		check(h.holding == g and g.held_by == h, "takes it")
		g.free()
		check(h.holding == null, "and doesn't hold on to something that's gone")
		h.free()
