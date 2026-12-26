extends SceneTree
## Checks everything that can be moved, found, switched, hacked and freed, on a real floor
## and without a server. FLOOR is a folder that tools/sample-floor.mjs has filled.

const DT := 1.0 / 72.0

var game: Node3D
var right: Hand
var left: Hand
var failed := 0
var told := []  # what the phones would hear


func check(ok: bool, what: String) -> void:
	failed += 0 if ok else 1
	print("%s %s" % ["ok  " if ok else "FAIL", what])


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	for part: Callable in [begin, pushing, small_things, throwing, bag, master_key, switches, moved_furniture, hacks, breaks, posts, pocket, captive, computer, office]:
		await part.call()
	print("END")
	quit(1 if failed else 0)


## Lets the game run by its own clock for a while.
func pass_time(seconds: float, each := Callable()) -> void:
	for i in ceili(seconds / DT):
		game._process(DT)
		if each.is_valid():
			each.call()
		if i % 50 == 0:
			await process_frame


func until(ready: Callable, seconds: float) -> bool:
	for i in ceili(seconds / DT):
		if ready.call():
			return true
		game._process(DT)
		if i % 50 == 0:
			await process_frame
	return ready.call()


func stand(at: Vector2, to := Vector2.INF, high := 1.6) -> void:
	game.walker.leave_stairs()
	Walker.put(game.origin, game.camera, Vector3(at.x, 0, at.y), 0.0)
	game.camera.position.y = high
	if to != Vector2.INF:
		game.camera.look_at(Vector3(to.x, high - 0.4, to.y))
	for h: Hand in game.hands:
		h.pull = 0.0
		h.squeeze = 0.0
		h.aim.global_transform = Transform3D(Basis(), game.camera.global_position + Vector3(0.2 if h == right else -0.2, -0.6, 0.1))
	for i in 3:
		game._process(DT)


## Brings the palm to a place.
func bring(h: Hand, to: Vector3, seconds := 0.15) -> void:
	var from := h.palm
	var n := ceili(seconds / DT)
	for i in n:
		h.aim.global_position += from.lerp(to, (i + 1.0) / n) - h.palm
		game._process(DT)
	await process_frame


func here() -> Vector2:
	return Vector2(game.camera.global_position.x, game.camera.global_position.z)


## No guards about, unless a test wants one.
func alone() -> Array[Guard]:
	var kept: Array[Guard] = game.guards.duplicate()
	for g in kept:
		g.reset()
	game.guards.clear()
	return kept


func with(list: Array[Guard]) -> void:
	game.guards.assign(list)


func begin() -> void:
	Settings.path = "user://test-settings-%d.cfg" % OS.get_process_id()
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	game.finder.stop()
	game.set_process(false)
	left = game.hands[0]
	right = game.hands[1]
	for hand: Hand in game.hands:
		hand.simulated = true
	var at := OS.get_environment("FLOOR")
	var mission: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(at.path_join("mission.json")))
	game.run = 1
	check(await game._begin({"run": 1, "rules": {"live": true}, "shot": 0, "seconds": 0, "mission": mission, "done": []}, FileAccess.get_file_as_bytes(at.path_join("building.bin"))), "the building comes in")
	game.watch.lively = false
	var arrays: Array = game.things._mesh.mesh.surface_get_arrays(0) if DisplayServer.get_name() != "headless" else []
	var made: Array = game.building._things
	check(made.is_empty() and (arrays.is_empty() or Array(arrays[Mesh.ARRAY_INDEX]).max() < arrays[Mesh.ARRAY_VERTEX].size()), "their corners are their own")
	check(game.level.things.size() > 100 and game.things._mesh.mesh != null, "%d things can be moved" % game.level.things.size())


## A clear bit of floor with room to walk east.
func open_floor(long := 1.6) -> Vector2:
	var level: Level = game.level
	for i in 4000:
		var p := level.somewhere()
		if p == Vector2.INF or level.data.zones[game.building.zone_at(p)].id.begins_with("hall") == false:
			continue
		var fine := true
		for k in 9:
			var q := p + Vector2(long * (k / 4.0 - 0.6), 0)
			fine = fine and not level._in_the_way(q) and not level._in_the_way(q + Vector2(0, 0.4)) and not level._in_the_way(q - Vector2(0, 0.4)) and level.slide(q, 0.5) == q
		if fine:
			return p
	return Vector2.INF


func pushing() -> void:
	var kept := alone()
	var level: Level = game.level
	var chair: Thing = level.things.filter(func(t: Thing) -> bool: return t.k == "chair")[0]
	var spot := open_floor()
	level.place_thing(chair, Vector3(spot.x, 0, spot.y), 0.3)
	stand(spot - Vector2(0.75, 0), spot)
	var noises := []
	var hear := func(_at: Vector3, radius: float, which: String, _v: float) -> void: noises.append([which, radius])
	game.things.heard.connect(hear)
	left.stick = Vector2(0, 1)
	await pass_time(0.7)
	left.stick = Vector2.ZERO
	check(chair.place.x > spot.x + 0.2 and here().x > spot.x - 0.3, "walking into a chair pushes it %.1f m along" % (chair.place.x - spot.x))
	check(noises.any(func(n: Array) -> bool: return n[0] == "roll" and n[1] > 1.0), "which can be heard")
	check(level.slide(chair.flat(), Walker.RADIUS).distance_to(chair.flat()) > 0.2, "and nobody walks through it")
	var was := chair.place
	stand(spot - Vector2(0.75, 0), spot)
	var end := level.land(here(), here() + Vector2(2.4, 0), Walker.RADIUS)
	check(end.distance_to(here()) > 2.0 and chair.place == was, "a jump goes past it")
	level.place_thing(chair, chair.home, chair.turn)

	var cabinet: Thing = level.things.filter(func(t: Thing) -> bool: return t.is_heavy())[0]
	var home := [cabinet.place, cabinet.turn]
	level.place_thing(cabinet, Vector3(spot.x, 0, spot.y), 0.0)
	level.rest_thing(cabinet)
	check(level._in_the_way(spot) and level.heavy_ahead(spot - Vector2(0.75, 0), Vector2.RIGHT), "guards have to go round a cabinet")
	stand(spot - Vector2(cabinet.size.x / 2.0 + 0.5, 0), spot)
	left.stick = Vector2(0, 1)
	await pass_time(1.2)
	left.stick = Vector2.ZERO
	var far := cabinet.place.x - spot.x
	check(far > 0.05 and far < 0.6, "it goes slowly, %.2f m in a second" % far)
	level.place_thing(cabinet, home[0], home[1])
	level.rest_thing(cabinet)
	check(not level._in_the_way(spot), "and the way is free again")
	game.things.heard.disconnect(hear)
	with(kept)


## Something to put things on: a big desk.
func desk() -> AABB:
	for b in game.level._hard:
		if absf(b.end.y - 0.74) < 0.03 and b.size.x > 0.9 and b.size.z > 0.6:
			return b
	return AABB()


func small_things() -> void:
	var kept := alone()
	var level: Level = game.level
	var top := desk()
	check(top.size.x > 0.0, "there's a desk")
	var t: Thing = game.things.add({"k": "mug"}, Vector3(top.get_center().x, 0.75, top.end.z - 0.15))
	stand(Vector2(top.get_center().x, top.end.z + 0.35), Vector2(top.get_center().x, top.get_center().z))
	await bring(right, t.place + Vector3(0, 0.05, 0.02))
	right.squeeze = 1.0
	await pass_time(0.1)
	check(game.things.held(right) == t and not game.pad.visible, "picks up a mug, without opening the menu")
	await bring(right, t.place + Vector3(0, 0.25, -0.1), 0.4)
	check(t.place.y > 0.85, "lifts it")
	right.squeeze = 0.0
	await pass_time(1.5)
	check(absf(t.place.y - top.end.y) < 0.03 and not t.loose and game.things.held(right) == null, "it lands on the desk, at %.3f m" % t.place.y)
	var y := t.place.y
	await pass_time(1.0)
	check(t.place.y == y, "and stays there")
	# On something that moves
	var carton: Thing = level.things.filter(func(u: Thing) -> bool: return u.k in ["carton", "files", "cabinet"] and u.place.y < 0.05 and u.size.y < 1.4 and u.riders.is_empty())[0]
	t.place = carton.place + Vector3(0, carton.size.y + 0.3, 0)
	game.things.throw(t, Vector3.ZERO)
	await pass_time(1.5)
	check(t.on == carton and absf(t.place.y - carton.top()) < 0.02, "it stands on a box")
	var by := t.place - carton.place
	level.place_thing(carton, carton.place + Vector3(0.1, 0, 0), carton.turn)
	check((t.place - carton.place).distance_to(by) < 0.001, "and goes where the box goes")
	level.place_thing(carton, carton.home, carton.turn)
	# Paper, crumpled
	var paper: Thing = game.things.add({"k": "paper"}, Vector3(top.get_center().x, 0.75, top.end.z - 0.15))
	stand(Vector2(top.get_center().x, top.end.z + 0.35), Vector2(top.get_center().x, top.get_center().z))
	game.things._frame = 0
	await bring(right, paper.place + Vector3(0, 0.02, 0))
	right.pull = 1.0
	await pass_time(0.1)
	check(game.things.held(right) == paper, "pinches a sheet of paper")
	right.squeeze = 1.0
	await pass_time(0.1)
	check(paper.k == "wad", "a fist crumples it")
	right.pull = 0.0
	right.squeeze = 0.0
	await pass_time(1.2)
	for x: Thing in [t, paper]:
		game.things.remove(x)
	with(kept)


func throwing() -> void:
	var g: Guard = game.guards.filter(func(x: Guard) -> bool: return x.post.is_empty())[0]
	var kept := alone()
	with([g])
	var spot := open_floor()
	g.reset()
	g.position = Vector3(spot.x + 0.6, 0, spot.y)
	g.facing = 0.0
	g._left = 30.0
	stand(Vector2(game.level.data.spawn.at[0], game.level.data.spawn.at[2]))
	var can: Thing = game.things.add({"k": "can"}, Vector3(spot.x - 0.7, 1.2, spot.y))
	game.things.throw(can, Vector3(-1.5, 0.5, 0))
	check(await until(func() -> bool: return g.mode == Guard.Mode.SEARCH, 3.0), "a can that hits the floor is heard")
	var close := [INF]
	await pass_time(4.0, func() -> void: close[0] = minf(close[0], g.position.distance_to(can.place)))
	check(close[0] < 1.6, "and looked into, from %.1f m" % close[0])
	check(can.place.y < 0.02 and game.level.sees(can.place + Vector3(0, 0.3, 0), Vector3(spot.x, 1.0, spot.y), true), "it's on the floor, on this side of the walls")
	g.reset()
	g.position = Vector3(spot.x + 0.6, 0, spot.y)
	g._left = 30.0
	can.place = Vector3(spot.x - 0.5, 1.2, spot.y)
	game.things.throw(can, Vector3(5, 1, 0))
	await pass_time(0.4)
	check(g.mode == Guard.Mode.SEARCH and g.last_seen.x < spot.x, "a guard who's hit goes where it came from")
	var wad: Thing = game.things.add({"k": "wad"}, Vector3(spot.x, 1.2, spot.y))
	for i in 60:  # against every wall there is, and through none
		wad.place = Vector3(spot.x, 1.2, spot.y)
		game.things.throw(wad, Vector3.RIGHT.rotated(Vector3.UP, i * TAU / 60.0) * 9.0 + Vector3(0, 1.5, 0))
		for k in 250:
			game.things.update(DT, game.camera.global_position)
		var size: Vector2 = game.level.size
		if wad.gone or wad.place.y < -0.01 or wad.place.x < 0.0 or wad.place.z < 0.0 or wad.place.x > size.x or wad.place.z > size.y or wad in game.things._air:
			check(false, "a wad got lost at %s" % wad.place)
			break
	check(not wad.gone, "nothing flies out of the building, or never lands")
	game.things.remove(can)
	game.things.remove(wad)
	with(kept)


func bag() -> void:
	var kept := alone()
	var finds: Array = game.level.data.finds
	check(finds.size() == 4, "four things are hidden here: %s" % [finds.map(func(f: Dictionary) -> String: return f.k)])
	stand(Vector2(game.level.data.spawn.at[0], game.level.data.spawn.at[2]))
	left.squeeze = 1.0
	await pass_time(0.05)
	check(game.pad.visible and game.pad.hand == left and game.pad._empty.visible, "grip in the air opens the menu, with an empty bag")
	left.squeeze = 0.0
	await pass_time(0.05)
	check(not game.pad.visible, "letting go shuts it")
	for f: Dictionary in finds:
		var t: Thing = game.level.things.filter(func(u: Thing) -> bool: return u.find.get("id", "") == f.id)[0]
		if t.cover:
			check(not game.things._can_take(t), "the %s is under a %s" % [t.k, t.cover.k])
			game.level.place_thing(t.cover, t.cover.place + Vector3(0.4, 0.3, 0), 0.0)
		var beside := Vector2.INF
		for i in 16:
			var p := t.flat() + Vector2.from_angle(i * TAU / 16.0) * 0.55
			if game.level.slide(p, Walker.RADIUS, false).distance_to(p) < 0.3 and game.level.sees(Vector3(p.x, 1.5, p.y), t.place + Vector3(0, 0.05, 0), true):
				beside = p
		stand(beside if beside != Vector2.INF else t.flat(), t.flat(), 1.6 if t.place.y > 0.4 else 0.9)
		game.things._frame = 0
		await bring(right, t.place + Vector3(0, 0.03, 0), 0.3)
		right.squeeze = 1.0
		await pass_time(0.1)
		for again in 3:
			if game.things.held(right) != t:  # another sheet lies on it too
				right.squeeze = 0.0
				await pass_time(0.1)
				right.squeeze = 1.0
				await pass_time(0.1)
		check(game.things.held(right) == t and "3:" + f.id in game._extras, "finds the %s" % Models.title(f))
		right.squeeze = 0.0
		await pass_time(0.1)
	check(game.bag.size() == 4 and game.level.things.all(func(t: Thing) -> bool: return not t.find.has("id")), "all four are in the bag")
	stand(Vector2(game.level.data.spawn.at[0], game.level.data.spawn.at[2]))
	left.squeeze = 1.0
	await pass_time(0.05)
	var pad: Pad = game.pad
	check(pad.visible and pad._items.size() == 4 and pad.slot(3).visible and not pad.slot(4).visible, "the menu shows them")
	var i: int = pad._items.map(func(x: Dictionary) -> String: return x.k).find("note")
	pad.slot(i).pressed.emit("")
	await pass_time(0.2)
	check(not pad.visible and game.things.held(left) and game.things.held(left).k == "note" and game.bag.size() == 3, "pressing one puts it into the hand that holds the menu")
	left.squeeze = 0.0
	await pass_time(0.1)
	check(game.bag.size() == 4, "and it goes back in when it's let go of")
	# Something ordinary, put in over the menu
	right.squeeze = 1.0
	await pass_time(0.05)
	var pen: Thing = game.things.add({"k": "pen"}, left.palm)
	game.things._frame = 0
	await bring(left, pen.place)
	left.pull = 1.0
	await pass_time(0.1)
	check(game.things.held(left) == pen, "takes a pen while the menu is open")
	await bring(left, pad.global_transform * Vector3(0.0, 0, 0.05), 0.3)
	left.pull = 0.0
	await pass_time(0.1)
	check(game.bag.size() == 5 and pad._items.size() == 5, "let go of over the menu, it goes into the bag")
	# Settings
	pad.button("settings").pressed.emit("settings")
	pad.button("comfort").pressed.emit("comfort")
	right.squeeze = 0.0
	await pass_time(0.05)
	check(Settings.comfort and not pad.visible, "comfort mode is on")
	var was := here()
	left.stick = Vector2(0, 1)
	await pass_time(0.5)
	left.stick = Vector2.ZERO
	check(here().distance_to(was) < 0.01, "so the left stick doesn't walk")
	Settings.comfort = false
	Settings.read()
	check(Settings.comfort, "it's still on next time")
	Settings.comfort = false
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Settings.path))
	# Slippers
	game.bag.append({"k": "slippers", "id": "slippers"})
	game.slippers = false
	pad.hand = left
	left.squeeze = 1.0
	game._pick(game.bag[-1])
	check(game.slippers and game.bag.size() == 6, "slippers are worn, and stay in the bag")
	left.squeeze = 0.0
	await pass_time(0.1)
	game.slippers = false
	with(kept)


func master_key() -> void:
	var kept := alone()
	var p: Puzzles = game.puzzles
	var gate: Dictionary = {}
	for g in p._gadgets:
		if g.type in ["keypad", "reader", "lamp"] and String(g.about.door).begins_with("gate"):
			gate = g
			break
	var out: Vector3 = gate.node.global_basis.z
	stand(Vector2(gate.node.global_position.x + out.x * 0.6, gate.node.global_position.z + out.z * 0.6), Vector2(gate.node.global_position.x, gate.node.global_position.z))
	right.squeeze = 1.0
	right.update(DT)
	var key: Thing = game.things.give({"k": "key", "id": "key", "known": true}, right)
	await pass_time(0.1)
	check(game.things.held(right) == key and not p.is_unlocked(gate.about.door), "holds the master key")
	await bring(right, gate.node.global_position + out * 0.1, 0.4)
	check(p.is_unlocked(gate.about.door) and key.gone, "held to a locked door, it opens it, and is used up")
	check(game._keyed.size() == 1 and game._keyed[0] in game._told, "the server hears it was the key: %s" % game._keyed[0])
	right.squeeze = 0.0
	await pass_time(0.05)
	with(kept)


func switches() -> void:
	var lights: Lights = game.storeys[0].lights
	var level: Level = game.level
	var building: Building = game.building
	var lit: Array = level.data.zones.filter(func(z: Dictionary) -> bool: return z.lamps > 0)
	var have := {}
	for s in lights.switches:
		have[s.zone] = true
	check(have.size() == lit.size(), "every room with lamps has a switch, %d in all" % lights.switches.size())
	var free: int = lights.switches.filter(func(s: Dictionary) -> bool:
		return level.sees(s.node.position + Vector3(0, 0, s.out * 0.5), s.node.position + Vector3(0, 0, s.out * 0.03), true)).size()
	check(free >= lights.switches.size() - 2, "%d of them aren't behind something" % free)
	var hall: Dictionary = lights.switches.filter(func(s: Dictionary) -> bool: return String(level.data.zones[s.zone].id).begins_with("hall"))[0]
	var at: Vector3 = hall.node.position + Vector3(0, 0, hall.out * 0.6)
	var lamps := []
	for i in 40:
		var r: Array = level.data.zones[hall.zone].rects[0]
		lamps.append(Vector3(r[0] + r[2] * randf(), 1.0, r[1] + r[3] * randf()))
	var were := lamps.map(func(p: Vector3) -> float: return building.light_at(p).length())
	var g: Guard = game.guards.filter(func(x: Guard) -> bool: return x.post.is_empty())[0]
	var kept := alone()
	with([g])
	g.position = Vector3(at.x + (3.0 if level.sees(at + Vector3.UP * 1.6, at + Vector3(3, 1.6, 0), true) else -3.0), 0, at.z)
	g._left = 60.0
	g.facing = g._toward(Vector2(at.x, at.z))
	stand(Vector2(level.data.spawn.at[0], level.data.spawn.at[2]))
	game.watch.guards.assign([g] as Array[Guard])
	hall.button.pressed.emit("")
	var darker := 1.0
	for i in lamps.size():
		darker = minf(darker, building.light_at(lamps[i]).length() / were[i])
	check(building.is_dark(hall.zone) and darker < 0.6, "a switch turns the lamps off")
	check(g.mode == Guard.Mode.ERRAND, "a guard who sees that wonders")
	check(await until(func() -> bool: return not building.is_dark(hall.zone), 14.0), "goes there, and turns them back on")
	check(await until(func() -> bool: return g.mode == Guard.Mode.PATROL, 70.0), "then goes on with the patrol")
	game.watch.guards.assign(kept)
	with(kept)


func moved_furniture() -> void:
	var level: Level = game.level
	var g: Guard = game.guards.filter(func(x: Guard) -> bool: return x.post.is_empty())[0]
	var kept := alone()
	with([g])
	game.watch.guards.assign([g] as Array[Guard])
	var spot := open_floor()
	var chair: Thing = level.things.filter(func(t: Thing) -> bool: return t.k == "chair" and t.home.distance_to(Vector3(spot.x, 0, spot.y)) > 2.0)[0]
	level.place_thing(chair, Vector3(spot.x, 0, spot.y), 0.5)
	g.position = Vector3(spot.x - 0.95, 0, spot.y)
	g.facing = g._toward(spot)
	g._left = 60.0
	check(await until(func() -> bool: return g.errand.get("kind", "") == "moved", 2.0), "a guard notices a chair where there wasn't one")
	check(await until(func() -> bool: return g.mode in [Guard.Mode.BACK, Guard.Mode.PATROL], 40.0), "looks around, and goes back")
	await pass_time(1.0)
	check(g.errand.is_empty(), "and doesn't mind it again")
	level.place_thing(chair, chair.home, chair.turn)
	game.watch.guards.assign(kept)
	with(kept)


func hacks() -> void:
	var g: Guard = game.guards.filter(func(x: Guard) -> bool: return x.post.is_empty())[0]
	var kept := alone()
	with([g])
	game.watch.guards.assign([g] as Array[Guard])
	var phones: Array = game.level.data.phones
	var near := {}
	for p: Dictionary in phones:  # the nearest that the guard can get to
		var s: Dictionary = game.office.spot(p.id)
		if not game.level.way(g.here(), s.stand).is_empty() and (near.is_empty() or g.position.distance_to(s.at) < g.position.distance_to(near.at)):
			near = s
			near.id = p.id
	g.position = Vector3(near.stand.x, 0, near.stand.y)
	var fixed := []
	game.watch.fixed.connect(func(id: String) -> void: fixed.append(id))
	game._show_hacks(["3:" + near.id, "1:phone1"])
	check(game.office._rings.size() == 1, "a telephone rings on this floor only")
	check(await until(func() -> bool: return not fixed.is_empty(), 20.0) and fixed == [near.id] and game.office._rings.is_empty(), "a guard goes and answers it")
	var gate: String = game.level.data.doors.filter(func(d: Dictionary) -> bool: return String(d.get("id", "")).begins_with("gate"))[0].id
	game._show_hacks(["3:" + gate])
	check(game.office._rings.has(gate), "the alarm of a door goes off")
	await until(func() -> bool: return fixed.size() > 1, 50.0)
	check(fixed.size() == 2 and game.office._rings.is_empty(), "and stops in the end")
	game.watch.guards.assign(kept)
	with(kept)


func breaks() -> void:
	var g: Guard = game.guards.filter(func(x: Guard) -> bool: return x.post.is_empty())[0]
	var kept := alone()
	with([g])
	game.watch.guards.assign([g] as Array[Guard])
	game.watch._smoke(g)
	await pass_time(1.5)
	check(g.smoking and g._ember.visible, "takes a smoke break")
	check(await until(func() -> bool: return not g.smoking, 20.0) and not g._ember.visible, "a short one")
	g.reset()
	check(game.watch._restroom(g) or game.level.data.restroom.is_empty(), "goes to the restroom")
	var whistled := [false]
	check(await until(func() -> bool:
		whistled[0] = whistled[0] or g._mouth.playing and g._mouth.stream == Sounds.get_stream("whistle")
		return g.mode == Guard.Mode.PATROL, 130.0) and whistled[0], "whistles in there, and comes back")
	g.reset()
	var h: Guard = kept.filter(func(x: Guard) -> bool: return x.post.is_empty() and x != g)[0]
	with([g, h])
	var spot := open_floor()
	g.position = Vector3(spot.x - 0.7, 0, spot.y)
	h.position = Vector3(spot.x + 0.7, 0, spot.y)
	game.watch._talk(g, h)
	await pass_time(3.0)
	check(g.errand.get("kind", "") == "talk" and h.errand.get("kind", "") == "talk" and absf(angle_difference(g.facing, -PI / 2.0)) < 0.3, "two of them stop for a talk")
	g.reset()
	h.reset()
	g.roams = true
	var went := {}
	await pass_time(60.0, func() -> void: went[Vector2i(g.here() / 2.0)] = true)
	check(went.size() > 8, "roams all over the place, %d patches in a minute" % went.size())
	g.roams = false
	g.reset()
	game.watch.guards.assign(kept)
	with(kept)


func posts() -> void:
	var level: Level = game.level
	var list: Array = game.guards.filter(func(x: Guard) -> bool: return not x.post.is_empty())
	if list.is_empty():
		print("ok   nobody sits here")
		return
	var g: Guard = list[0]
	var kept := alone()
	with([g])
	stand(Vector2(level.data.spawn.at[0], level.data.spawn.at[2]))
	await pass_time(0.5)
	check(g.is_seated() == bool(g.post.sits) and g.eye().y < 1.3, "a guard sits and watches")
	if g.post.has("asleep"):
		check(await until(func() -> bool: return g.asleep, g.post.awake + 5.0), "and nods off")
		await pass_time(3.0)
		check(g._zs[0].visible and g.sight_of(g.position + g.ahead() * 2.0 + Vector3(0, 1.6, 0), false) == 0.0, "Zzz")
		g.hear(g.position + Vector3(1, 0, 0), 1.2)
		check(g.asleep, "a soft step doesn't wake them")
		check(await until(func() -> bool: return not g.asleep, g.post.asleep + 5.0) and g.mode == Guard.Mode.PATROL, "until they wake with a start")
		g.reset()
	var post := g.here()
	g.send({"at": post + Vector2(-sin(g.facing), -cos(g.facing)) * 2.0, "look": g.position, "stay": 0.5})
	await pass_time(2.0)
	check(not g.is_seated() and g.here().distance_to(post) > 0.5, "gets up when something is the matter")
	check(await until(func() -> bool: return g.is_seated(), 25.0) and g.here().distance_to(post) < 0.12, "and sits down again, %.2f m off" % g.here().distance_to(post))
	g.reset()
	with(kept)


func pocket() -> void:
	var level: Level = game.level
	var g: Guard = game.guards[int(level.data.carry.guard)]
	var color: String = level.data.carry.color
	check(g._pocket != null, "a guard has the %s card on them" % color)
	var kept := alone()
	with([g])
	if g.post.has("asleep"):
		await until(func() -> bool: return g.asleep, g.post.awake + 5.0)
		await pass_time(2.0)
	g._left = 30.0
	g._doze(DT)
	var at: Vector3 = g._pocket.global_position
	stand(Vector2(at.x, at.z) + (Vector2(at.x, at.z) - g.here()).normalized() * 0.45, Vector2(at.x, at.z), 1.1)
	await bring(right, at, 0.2)
	right.pull = 1.0
	await pass_time(0.1)
	check("card-" + color in game.puzzles.steps and right.holding == game.puzzles._cards[color].grip and g._pocket == null, "it can be taken")
	right.pull = 0.0
	await pass_time(0.05)
	check(game.puzzles._cards[color].grip.get_parent() == left.wrist and g.mode != Guard.Mode.AIM, "without being noticed, and hangs on the sleeve")
	g.reset()
	with(kept)


func captive() -> void:
	var kept := alone()
	var c: Captive = game.captive
	check(c != null and c.ropes.size() == 2, "someone is tied to a chair")
	var level: Level = game.level
	for d: Dictionary in level.data.doors:
		if String(d.get("id", "")).begins_with("gate") or d.get("id", "") == "cell":
			level.set_door(d.id, false)
	var front := c.here() + Vector2(-sin(c._facing), -cos(c._facing)) * 0.75
	stand(front, c.here(), 1.2)
	await pass_time(0.3)
	check(c._begged, "and asks for help")
	var chest := c.ropes[0]
	await bring(right, chest.global_transform * Vector3(0, 0, -0.17), 0.3)
	right.squeeze = 1.0
	await pass_time(0.1)
	check(right.holding == chest, "takes hold of the rope")
	await bring(right, right.palm + Vector3(-sin(c._facing), 0, -cos(c._facing)) * 0.3, 0.3)
	check(c.ropes.size() == 1, "and pulls it off")
	right.squeeze = 0.0
	await pass_time(0.1)
	c.ropes[0].on_far.call(left)
	check(c.is_free and "3:captive" in game._extras, "the other one too")
	await pass_time(1.0)
	check("Thank you" in c._words.text, "“Thank you!”")
	var from := c.position
	var went := [0.0]
	check(await until(func() -> bool:
		if is_instance_valid(c):
			went[0] = maxf(went[0], c.position.distance_to(from))
		return game.captive == null, 60.0), "they leave by themselves, %.0f m" % went[0])
	with(kept)


func computer() -> void:
	var kept := alone()
	var c: Computer = game.computers[0]
	var d := c.desktop
	var front := c.global_transform * Vector3(0, 0, 0.75)
	stand(Vector2(front.x, front.z), Vector2(c.position.x, c.position.z), 1.25)
	await pass_time(0.1)
	check(c._is_on, "the computer wakes up")
	await process_frame
	d.typed = "secret"
	d._type("enter")
	check(d.page == "login" and d._wrong, "a wrong password is refused")
	# With the mouse
	await bring(right, c.mouse.global_position, 0.2)
	right.squeeze = 1.0
	await pass_time(0.1)
	check(right.holding == c.mouse, "takes the mouse")
	d.point(Vector2(320, 120))
	var was := d.cursor
	await bring(right, right.palm + c.global_basis.x * 0.03, 0.2)
	check(d.cursor.x > was.x + 60.0 and absf(d.cursor.y - was.y) < 40.0, "which moves the arrow, by %d" % (d.cursor.x - was.x))
	right.squeeze = 0.0
	await pass_time(0.05)
	for k in "password":
		d._type(k)
	d._type("enter")
	check(d.page == "desktop", "“password” is right")
	d._spots = [[Rect2(0, 0, 50, 50), "file:0"], [Rect2(60, 0, 50, 50), "eyespy"]]
	d.point(Vector2(20, 20))
	c.press()
	check(d.window == "", "one click chooses a file")
	d._spots = [[Rect2(0, 0, 50, 50), "file:0"], [Rect2(60, 0, 50, 50), "eyespy"]]
	c.press()
	check(d.window == "file" and "Code" in d.files[0].text, "a second one opens it")
	d._shut()
	d._start("eyespy")
	await pass_time(0.3)
	check(d.window == "eyespy" and c._watching == game.level.data.captive.room and c._eye.global_position.y > 2.0, "EyeSpy shows the captive's room")
	with(kept)


func office() -> void:
	var o: Office = game.office
	check(o._screens.multimesh.instance_count == game.level.data.screens.size() and o._screens.multimesh.instance_count > 0, "screens show pictures")
	check(o._music.size() > 0, "there's music in %d rooms" % o._music.size())
	var most := [0.0, 0, 0.0]
	await pass_time(40.0, func() -> void:
		if o._off > 0.1 and most[2] <= 0.1:
			most[1] += 1
		most[2] = o._off
		most[0] = maxf(most[0], o._off))
	check(most[1] > 2 and most[1] < 60 and most[0] <= Office.DIP, "a bad lamp dips %d times in 40 seconds" % most[1])

