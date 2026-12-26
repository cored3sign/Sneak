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
	doors()
	crouching()
	hearing_and_sight()
	await armed()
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


## Doors swing on their hinges, and hide what's behind them however far open they are.
func doors() -> void:
	var level := small()
	level.set_door("d", true)
	check(level.is_locked("d") and level.way(Vector2(6, 2), Vector2(6, 8)).is_empty(), "guards can't pass a locked door")
	level.unlock("d")
	check(not level.is_open("d") and not level.way(Vector2(6, 2), Vector2(6, 8)).is_empty() and not level.sees(Vector3(3, 1.6, 3), Vector3(3, 1.6, 7)), "unlocked, it stays shut, and guards could open it")
	var h := level.hinges("d")
	var free: Vector2 = h.end
	level.swing("d", 0.4)
	check(level.hinges("d").end.distance_to(free) > 0.3 and signf(level.hinges("d").end.y - 5.0) == h.into, "it swings into its room")
	check(level.slide(Vector2(3, 4.85), 0.22) != Vector2(3, 4.85), "a crack isn't wide enough to walk through")
	check(level.hinges("d").wide == Level.FLAT, "there's room to fold it back against the wall")
	level.swing("d", Level.WIDE)
	var leaf: Vector2 = level.hinges("d").hinge.lerp(level.hinges("d").end, 0.6)
	check(not level.sees(Vector3(leaf.x - 0.5, 1.6, leaf.y), Vector3(leaf.x + 0.5, 1.6, leaf.y)) and level.sees(Vector3(3, 1.6, 7), Vector3(3, 1.6, 3)), "one can hide behind an open door")
	level.soften("d")
	check(level.slide(leaf, 0.22) == leaf, "a moving door goes past whoever is in its way")
	level.settle("d", leaf, 0.22)
	check(level.slide(leaf, 0.22) == leaf, "and lets them step out")
	level.settle("d", leaf + Vector2(1, 0), 0.22)
	check(level.slide(leaf + Vector2(0.05, 0), 0.22).distance_to(leaf) > 0.21, "and not walk through it")
	level.swing("d", 0.0)
	var guard := Guard.new().setup(level, {"name": "D", "path": [[3.0, 2.0], [3.0, 8.0]], "loop": false, "start": 0, "speed": 1.0, "wait": 1.0})
	root.add_child(guard)
	var told := []
	var goal := [-1.0]
	guard.opens.connect(func(id: String, on: bool) -> void:
		if told.is_empty() or told[-1] != on:
			told.append(on)
		goal[0] = Level.WIDE if on else 0.0)
	var through := false
	for i in 72 * 8:
		guard.update(1.0 / 72.0, Vector3(15, 1.6, 9), false, false)
		if goal[0] >= 0.0:
			level.swing("d", move_toward(level.hinges("d").angle, goal[0], 2.6 / 72.0))
		through = through or absf(guard.position.z - 5.0) < 0.05 and not level.is_open("d")
	check(told == [true, false] and not through and guard.position.z > 7.0 and level.hinges("d").angle == 0.0, "a guard opens a shut door on the patrol, goes through, and shuts it again")
	guard.free()


## Crouching is real, and measured against the player's own height.
func crouching() -> void:
	var origin := Node3D.new()
	var camera := Node3D.new()
	root.add_child(origin)
	origin.add_child(camera)
	var level := Level.new({"size": [40, 40], "height": 2.8, "doorHeight": 2.1, "rooms": [], "doors": [], "boxes": []})
	for tall: float in [1.75, 1.2]:
		var w := Walker.new()
		camera.position = Vector3(20, tall, 20)
		w.measure(camera)
		var steps := func(high: float) -> Array:
			var loud := 0.0
			var from := camera.global_position
			camera.position.y = high
			for i in 72:
				w.update(1.0 / 72.0, origin, camera, Vector2(0, 1), Vector2.ZERO, level)
				loud = maxf(loud, w.noise)
			return [loud, Vector2(from.x - camera.global_position.x, from.z - camera.global_position.z).length(), w.low]
		var up: Array = steps.call(tall)
		var nod: Array = steps.call(tall * 0.88)
		var down: Array = steps.call(tall * 0.7)
		check(up[0] > 4.0 and not up[2] and nod[0] > 4.0 and not nod[2] and down[0] == 0.0 and down[2] and down[1] < up[1] * 0.6, "eyes at %.2f m: crouching is slower and silent, nodding isn't crouching" % tall)
	origin.free()
	var hud := Hud.new()
	root.add_child(hud)
	hud.hear(4.5, 0.4)
	hud.update(0.0, false)
	check(roundi(hud.level * 100) == 40 and roundi(hud.loudness) == 56 and hud._number.text == "56 dB", "the meter shows a loud step, and how far it is from being heard")
	hud.update(3.0, true)
	check(hud.level == 0.0 and hud._number.text == "25 dB" and hud._word.text == "Crouched", "then silence, and crouching")
	hud.free()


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
	guard.position = Vector3(12, 0, 5.6)
	guard.facing = PI
	check(guard.sight_of(Vector3(12, 1.6, 8.6), false) > 0.0 and guard.sight_of(Vector3(12, 0.9, 8.3), true) == 0.0, "sees a head above a cubicle wall, and nobody who ducks behind it")
	guard.reset()
	guard.update(0.01, nobody, false, true)
	check(guard.earshot(Vector3(9, 0, 6.5), 2.0) < guard.earshot(Vector3(7, 0, 6.5), 2.0) and guard.earshot(Vector3(6, 0, 6.5), 2.0) >= 1.0, "a noise counts for more close by")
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
		if d.has("id") and not Level.is_plain(d.id):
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


## The gun is in both hands, whatever the body does, and no two guards on a floor look the same.
func armed() -> void:
	var level := small()
	var kinds := {}
	var worst := 0.0
	var spent := 0
	var runs := 0
	for n in 3:
		var g := Guard.new().setup(level, {"name": "ABC"[n], "path": [[5.0, 6.5], [17.0, 6.5]], "loop": false, "start": 0, "speed": 1.0, "wait": 1.0})
		root.add_child(g)
		kinds["%d %d" % [g.looks.build, g.looks.gun]] = true
		var s: Skeleton3D = g._arms.get_skeleton()
		var t: Transform3D = g._body.global_transform.affine_inverse()
		g._arms.active = true
		for move: String in ["Walk", "Idle_Gun", "Idle_Gun_Pointing"]:
			for up: float in [0.0, 1.0]:
				g._arms.raised = up
				g._moves.play("CharacterArmature|" + move, 0)
				g._moves.advance(0.4)
				var before := Time.get_ticks_usec()
				g._arms._process_modification()
				spent += Time.get_ticks_usec() - before
				runs += 1
				t = g._body.global_transform.affine_inverse()
				var gun: Transform3D = t * g._arms._gun.global_transform
				var barrel := -gun.basis.z.normalized()
				worst = maxf(worst, barrel.angle_to(Vector3.FORWARD) if up == 1.0 else 0.0)
				for side in ["L", "R"]:
					var palm: Vector3 = (t * s.global_transform * s.get_bone_global_pose(s.find_bone("Middle2." + side))).origin
					var spot: Vector3 = gun.origin if side == "R" else gun.origin + gun.basis.orthonormalized() * (Guns.HOLDS[g.looks.gun].left as Vector3)
					worst = maxf(worst, palm.distance_to(spot) - 0.085)
		g.free()
	check(kinds.size() == 3, "three guards, three builds and guns")
	check(worst < 0.05, "both hands are on every gun, and it points ahead when aimed (%.3f off)" % worst)
	print("ok   posing the arms takes %.2f ms" % (spent / 1000.0 / runs))
	await process_frame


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
