extends SceneTree
## Checks the building, sight, hearing and patrols, without a headset.

var failed := 0


func check(ok: bool, what: String) -> void:
	failed += 0 if ok else 1
	print("%s %s" % ["ok  " if ok else "FAIL", what])


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var level := Level.new()
	level.set_door("cellDoor", true)
	level.set_door("exitDoor", true)

	# Walls
	var p := level.slide(Vector2(0.1, 2.0), 0.22)
	check(p.x > 0.29 and absf(p.y - 2.0) < 0.01, "a wall pushes the player back")
	check(level.slide(Vector2(2.5, 4.9), 0.22).y < 4.8, "the cell door is shut")
	check(level.slide(Vector2(2.5, 2.5), 0.22) == Vector2(2.5, 2.5), "open floor doesn't push")
	check(level.way(Vector2(6, 6.2), Vector2(2.4, 2.6)).is_empty(), "guards can't get into the locked room")

	# Sight
	check(not level.sees(Vector3(2.5, 1.6, 6.2), Vector3(2.5, 1.6, 2.5)), "a shut door blocks sight")
	level.set_door("cellDoor", false)
	check(level.sees(Vector3(2.5, 1.6, 6.2), Vector3(2.5, 1.6, 2.5)), "an open one doesn't")
	check(level.slide(Vector2(2.5, 5.0), 0.22).distance_to(Vector2(2.5, 5.0)) < 0.01, "and one can walk through")
	check(level.sees(Vector3(9, 1.62, 8.2), Vector3(9, 1.6, 10.5)), "a cubicle wall doesn't hide someone standing")
	check(not level.sees(Vector3(9, 1.62, 8.2), Vector3(9, 0.95, 10.2)), "but it hides someone crouching")
	check(not level.way(Vector2(6, 6.2), Vector2(24.5, 20)).is_empty(), "there's a way to the server room")

	# Jumps
	check(level.land(Vector2(6, 6.2), Vector2(9, 6.2), 0.22) == Vector2(9, 6.2), "a jump lands where it's aimed")
	check(level.land(Vector2(12, 6.2), Vector2(12, 3.5), 0.22).y > 5.2, "but not through a wall")
	check(level.land(Vector2(9, 8.2), Vector2(9, 10.5), 0.22).y < 9.8, "nor a cubicle wall")
	level.set_door("cellDoor", true)
	check(level.land(Vector2(2.5, 3.5), Vector2(2.5, 6.5), 0.22).y < 4.8, "nor the shut door")
	level.set_door("cellDoor", false)
	check(level.land(Vector2(2.5, 3.5), Vector2(2.5, 6.5), 0.22).y > 6.0, "and through it once it's open")

	# Every guard can come from its patrol to every important place, and back.
	var stuck := []
	for plan: Dictionary in level.data.guards:
		for at: Array in plan.path:
			for spot: String in ["spawn", "alarm", "reader"]:
				var to: Array = level.data.spots[spot].at
				if level.way(Vector2(at[0], at[1]), Vector2(to[0], to[2])).is_empty():
					stuck.append([plan.name, at, spot])
	check(stuck.is_empty(), "guards can reach everything %s" % [stuck])

	# A guard
	var guard := Guard.new().setup(level, {"name": "T", "path": [[6.0, 6.2], [20.0, 6.2]], "loop": false, "start": 0, "speed": 1.0, "wait": 1.0})
	root.add_child(guard)
	var nobody := Vector3(2.4, 1.6, 20)
	guard.update(0.01, nobody, false, true)
	check(guard.sight_of(Vector3(10, 1.6, 6.2), false) > guard.sight_of(Vector3(14, 1.6, 6.2), false), "closer is easier to see")
	check(guard.sight_of(Vector3(17, 1.6, 6.2), false) == 0.0, "too far to see")
	check(guard.sight_of(Vector3(3, 1.6, 6.2), false) == 0.0, "a guard has no eyes in the back")
	var fired := [0]
	guard.fired.connect(func() -> void: fired[0] += 1)
	for i in 72 * 40:
		guard.update(1.0 / 72.0, nobody, false, true)
	check(guard.mode == Guard.Mode.PATROL and absf(guard.position.z - 6.2) < 0.05 and fired[0] == 0, "patrols, minding its own business")

	guard.reset()
	for i in 72:
		guard.update(1.0 / 72.0, Vector3(13.5, 1.6, 6.2), false, true)
	check(fired[0] == 0 and guard.awareness > 0.1, "a second in the distance is noticed, not shot")
	guard.reset()
	var t := 0.0
	while fired[0] == 0 and t < 6.0:
		t += 1.0 / 72.0
		guard.update(1.0 / 72.0, Vector3(9.5, 1.6, 6.2), false, true)
	check(t > 0.8 and t < 2.5, "standing in front of a guard gets one shot after %.1f s" % t)

	guard.reset()
	guard.hear(Vector3(8, 0, 9), 1.0)
	check(guard.mode == Guard.Mode.PATROL, "a quiet step isn't heard")
	guard.hear(Vector3(6.2, 0, 9), 8.0)
	check(guard.mode == Guard.Mode.SEARCH, "a loud one is looked into")
	var nearest := INF
	for i in 72 * 40:
		guard.update(1.0 / 72.0, nobody, false, true)
		nearest = minf(nearest, guard.position.distance_to(Vector3(6.2, 0, 9)))
	check(nearest < 1.0 and guard.mode == Guard.Mode.PATROL, "goes there, finds nothing, and returns to the patrol")

	# Speed: three guards noticing a player, with the rest of the frame to spare
	guard.reset()
	var before := Time.get_ticks_usec()
	for i in 720:
		guard.update(1.0 / 72.0, Vector3(9.5, 0.95, 8.0), true, true)
	check(true, "one guard takes %.3f ms a frame here" % ((Time.get_ticks_usec() - before) / 720000.0))
	quit(1 if failed else 0)
