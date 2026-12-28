extends SceneTree
## Plays a whole game against a local server with made-up controller input: finds the
## game, is let in, uses everything in the building with its fingers, is shot, drops the
## connection, walks down the stairs, and out. It works out the order by itself, so any
## building will do.
## Run with tools/test-quest.sh.

var game: Node3D
var left: Hand
var right: Hand
var failed := 0
var walked := 0.0
var pulled := false


func check(ok: bool, what: String) -> void:
	failed += 0 if ok else 1
	print("%s %s" % ["ok  " if ok else "FAIL", what])


func _initialize() -> void:
	play.call_deferred()


## Waits in real time, for the network. The game's own clock runs faster here.
func until(ready: Callable, seconds := 6.0) -> bool:
	var deadline := Time.get_ticks_msec() + int(seconds * 1000)
	while not ready.call() and Time.get_ticks_msec() < deadline:
		OS.delay_msec(2)
		await process_frame
	return ready.call()


func frames(n: int) -> void:
	for i in n:
		await process_frame


# ------------------------------------------------------------------ hands

func finger(h: Hand) -> Vector3: return h.tips[1]
func pinch(h: Hand) -> Vector3: return h.pinch_at
func middle(h: Hand) -> Vector3: return h.palm.lerp(h.pinch_at, 0.5)


## Hands by the sides, open.
func rest() -> void:
	for h: Hand in [left, right]:
		h.pull = 0.0
		h.squeeze = 0.0
		h.aim.transform = Transform3D(Basis(), game.camera.position + Vector3(0.25 if h == right else -0.25, -0.6, 0.1))
	await frames(8)


## Moves a hand in a straight line until some part of it is at `to`.
func reach(h: Hand, part: Callable, to: Vector3, steps := 10) -> void:
	var from: Vector3 = part.call(h)
	for i in steps:
		var off: Vector3 = h.aim.global_basis.inverse() * (part.call(h) - h.aim.global_position)
		h.aim.global_position = from.lerp(to, (i + 1.0) / steps) - h.aim.global_basis * off
		await process_frame


## Points into the wall that a thing hangs on, from a bit in front of it.
func face(h: Hand, thing: Node3D) -> void:
	h.aim.global_basis = thing.global_basis.orthonormalized()
	h.aim.global_position = thing.global_transform * Vector3(0, 0, 0.4)
	await frames(12)


## Points from half a metre and pulls the trigger.
func click(button: RayButton) -> void:
	var from := button.global_transform * Vector3(0.05, 0.1, 0.5)
	right.aim.look_at_from_position(from, button.global_position, Vector3.UP if absf(button.global_basis.z.y) < 0.9 else Vector3.FORWARD)
	right.pull = 0.0
	await create_timer(0.3).timeout
	right.pull = 1.0
	await frames(3)
	right.pull = 0.0
	await frames(3)


## Pushes the fingertip through a button.
func poke(button: RayButton) -> void:
	await face(right, button)
	right.squeeze = 1.0  # a fist this close to a button doesn't open the Grab menu
	await frames(4)
	await reach(right, finger, button.global_transform * Vector3(0, 0, 0.05), 6)
	await reach(right, finger, button.global_transform * Vector3(0, 0, -0.03), 14)
	await reach(right, finger, button.global_transform * Vector3(0, 0, 0.12), 6)
	await create_timer(0.1).timeout


## Pushes a breaker over with a fingertip.
func flip(back: RayButton, on: bool) -> void:
	var y := -0.05 if on else 0.05
	await face(right, back)
	right.squeeze = 1.0
	await frames(4)
	await reach(right, finger, back.global_transform * Vector3(0, y, 0.12), 6)
	await reach(right, finger, back.global_transform * Vector3(0, y, 0.035), 6)
	await reach(right, finger, back.global_transform * Vector3(0, -y, 0.035), 10)
	await reach(right, finger, back.global_transform * Vector3(0, -y, 0.12), 6)


## Takes hold of the main switch and pulls it down.
func throw(g: Dictionary) -> void:
	var lever: Node3D = g.lever
	var at: Node3D = g.node
	var spot := func(a: float) -> Vector3: return at.global_transform * (lever.position + Vector3(0, cos(a), sin(a)) * 0.15)
	right.squeeze = 0.0
	await face(right, at)
	await reach(right, middle, spot.call(Puzzles.LEVER_UP))
	right.squeeze = 1.0
	await frames(3)
	check(right.holding != null, "takes hold of the main switch")
	for i in 24:
		await reach(right, middle, spot.call(lerpf(Puzzles.LEVER_UP, Puzzles.LEVER_DOWN + 0.1, (i + 1) / 24.0)), 1)
	right.squeeze = 0.0
	await create_timer(0.3).timeout
	check(right.holding == null, "and lets go of it")


## Pinches a wire and tears it out.
func tear(wire: Grip) -> void:
	await face(right, wire)
	await reach(right, pinch, wire.global_position)
	right.pull = 1.0
	await frames(10)
	await reach(right, pinch, wire.global_transform * Vector3(0, 0, 0.14), 12)
	right.pull = 0.0
	await frames(10)


## Opens a door that isn't locked: the first by its handle, later ones by pointing at it.
func open_door(id: String) -> void:
	var p: Puzzles = game.puzzles
	var handle := p.grip(id + ".handle")
	var by_hand := not pulled
	if by_hand:
		pulled = true
		var d: Dictionary = game.level.hinges(id)
		var off := func(at: Vector3) -> float: return Vector2(at.x, at.z).distance_to(d.hinge)
		check(off.call(handle.global_position) > d.w * 0.7, "the handle is on the side away from the hinges")
		check(not game.level.sees(game.camera.global_position, game.camera.global_position + (handle.global_position - game.camera.global_position) * Vector3(2, 0, 2)), "nobody sees through the shut door")
		var stood := here()
		await turn(id, 1.5)
		check(game.level.is_open(id) and right.holding == null, "opens the door by its handle")
		check(here().distance_to(stood) < 0.02, "which doesn't push anyone around")
		await turn(id, 0.05)
		await create_timer(0.3).timeout
		check(game.level.hinges(id).angle == 0.0, "pulls it shut again, and it latches")
	right.aim.look_at_from_position(game.camera.global_position + Vector3(0, -0.2, 0), handle.global_position)
	right.squeeze = 0.0
	await frames(6)
	right.squeeze = 1.0
	await frames(3)
	right.squeeze = 0.0
	await create_timer(1.0).timeout
	if not game.level.is_open(id):
		check(false, "door %s doesn't open" % id)
	await rest()


## Takes a door's handle and swings the door.
func turn(id: String, angle: float) -> void:
	var handle: Grip = game.puzzles.grip(id + ".handle")
	var d: Dictionary = game.level.hinges(id)
	right.squeeze = 0.0
	right.aim.global_basis = Basis()
	await frames(4)
	var start: float = d.angle
	await reach(right, middle, handle.global_position)
	right.squeeze = 1.0
	await frames(3)
	check(right.holding == handle, "takes hold of the handle")
	var arm := handle.global_position - Vector3(d.hinge.x, handle.global_position.y, d.hinge.y)
	for i in 30:
		var by: float = (lerpf(start, angle, (i + 1) / 30.0) - start) * d.way
		await reach(right, middle, Vector3(d.hinge.x, handle.global_position.y, d.hinge.y) + arm.rotated(Vector3.UP, by), 1)
	right.squeeze = 0.0
	await frames(3)


# ------------------------------------------------------------------ getting about

func here() -> Vector2:
	return Vector2(game.camera.global_position.x, game.camera.global_position.z)


func room() -> String:
	return game.level.room_at(here())


## Walks there with the stick, around the furniture.
func walk_to(to: Vector2) -> bool:
	for corner in game.level.way(here(), to):
		var steps := 0
		while here().distance_to(corner) > 0.12 and steps < 3000 and game.state == game.State.PLAYING:
			var door: String = game.level.shut_door_between(here(), here() + (corner - here()).limit_length(0.7))
			if door != "":
				left.stick = Vector2.ZERO
				await open_door(door)
			game.camera.look_at(Vector3(corner.x, game.camera.global_position.y, corner.y))
			left.stick = Vector2(0, 1)
			steps += 1
			var before := here()
			await process_frame
			walked += here().distance_to(before)
	left.stick = Vector2.ZERO
	return here().distance_to(to) < 0.4


## Where to stand to use something, if one can get there now.
func stand_by(g: Dictionary) -> Vector2:
	var level: Level = game.level
	var out: Vector3 = g.node.global_basis.z
	var at: Vector3 = g.node.global_position
	var ideal := Vector2(at.x + out.x * 0.55, at.z + out.z * 0.55)
	var best := Vector2.INF
	for i in range(-3, 4):
		for j in range(-3, 4):
			var p := ((ideal / Level.CELL).round() + Vector2(i, j)) * Level.CELL
			if level._grid.is_in_boundsv(Vector2i(p / Level.CELL)) and not level._grid.is_point_solid(Vector2i((p / Level.CELL).round())) \
					and p.distance_to(Vector2(at.x, at.z)) < 0.9 and p.distance_to(ideal) < best.distance_to(ideal) \
					and level.sees(Vector3(p.x, 1.4, p.y), at + out * 0.06 + Vector3.UP * 0.06, true) and not level.way(here(), p).is_empty():
				best = p
	return best


# ------------------------------------------------------------------ the things in the building

func use(g: Dictionary) -> void:
	var p: Puzzles = game.puzzles
	var about: Dictionary = g.about
	match g.type:
		"panel":
			for i in about.want.size():
				if g.on[i] != about.want[i]:
					await flip(p.button("%s.breaker%d" % [about.step, i]), about.want[i])
			check(g.on == about.want, "flips the breakers of %s with a fingertip" % about.tag)
			await throw(g)
		"keypad":
			for d: String in about.code:
				await poke(p.button("%s.key%s" % [about.door, d]))
		"card":
			var card := p.grip("card-" + about.color)
			right.aim.look_at_from_position(game.camera.global_position, card.global_position)
			await frames(10)
			await reach(right, pinch, card.global_position)
			right.pull = 1.0
			await frames(10)
			check(right.holding == card, "picks up the %s card" % about.color)
			await rest()
			check(card.get_parent() == left.wrist and card.visible, "which then hangs on the left sleeve")
		"reader":
			var card := p.grip("card-" + about.color)
			await reach(left, func(_h: Hand) -> Vector3: return card.global_position, g.face.global_position)
			await frames(3)
		"alarm":
			for w: String in about.order:
				await tear(p.grip("wire-" + w))
	await rest()


var kept: Array[Guard] = []


## Uses everything there is on a floor, in any order that works.
func cross(pad: Dictionary, start: Vector2) -> void:
	var p: Puzzles = game.puzzles
	var level: Level = game.level
	var guards: Array[Guard] = game.guards.duplicate()
	var number := level.number
	kept = guards
	if number < 3:
		game.guards.clear()
	var left_over: Array = p._gadgets.filter(func(g: Dictionary) -> bool: return g.about.has("step") or g.about.get("door", "") == "exit" and g.type == "reader")
	var was_shot := number < 3
	var dropped := number < 3
	var early := false
	while not left_over.is_empty():
		var next := {}
		var spot := Vector2.INF
		var near := INF
		for g: Dictionary in left_over:
			if g.type == "reader" and not "card-" + g.about.color in p.steps or g.type == "keypad" and not p._powered(g):
				continue
			if g.about.get("door", "") == "exit" and "alarm" in p.steps and left_over.size() > 1:
				continue
			if g.about.get("door", "") == "exit" and early and not "alarm" in p.steps:
				continue
			var s := stand_by(g)
			if s != Vector2.INF and s.distance_to(here()) < near:
				near = s.distance_to(here())
				next = g
				spot = s
		if next.is_empty():
			check(false, "stuck with %s left" % [left_over.map(func(g: Dictionary) -> String: return g.type + " " + g.about.get("step", ""))])
			break
		var step: String = next.about.get("step", "open")
		if not await walk_to(spot):
			check(false, "can't walk to %s in room %s, from %s to %s, by %s" % [step, next.about.room, here(), spot, level.way(here(), spot)])
			break
		if step == "open" and not "alarm" in p.steps:
			early = true
			await click(p.button("exit.reader"))
			check(not "open" in p.steps, "the exit stays shut while the alarm is on")
			await rest()
			continue
		if next.type == "keypad" and next == pad and number == 3:
			for d in "0000" if next.about.code[0] != "0" else "1111":
				await poke(p.button("cell.key" + d))
			check(pad.typed == "" and not step in p.steps, "a wrong code is refused")
		if next.type == "card" and not dropped:
			print("DO drop")
			await until(func() -> bool: return not game.link.is_open())
		if next.type == "alarm":
			game.guards.append_array(guards)
			var wrong: String = next.about.wires.filter(func(w: String) -> bool: return w != next.about.order[0])[0]
			await tear(p.grip("wire-" + wrong))
			check(guards.all(func(g: Guard) -> bool: return g.mode == Guard.Mode.SEARCH), "a wrong wire calls the guards")
			game.guards.clear()
		await use(next)
		check(step in p.steps, "%s in room %s: %s" % [next.type, next.about.room, step])
		if not step in p.steps:
			break
		left_over.erase(next)
		if next.type == "card" and not dropped:
			dropped = true
			check(not game.link.is_open(), "that was while offline")
			check(await until(func() -> bool: return game.link.is_open(), 12.0), "reconnects")
		if next == pad and number == 3 and not was_shot:
			was_shot = true
			await create_timer(1.5).timeout
			var r: Array = level.data.rooms.filter(func(q: Dictionary) -> bool: return q.id == level.door("cell").rooms[0])[0].r
			for g in guards:
				g.position = Vector3(r[0] + r[2] / 2.0, 0, r[1] + r[3] / 2.0)
				g.facing = g._toward(here())
			check(await until(func() -> bool: return game.state == game.State.DOWN, 10.0), "a guard shoots")
			check(await until(func() -> bool: return game.state == game.State.PLAYING, 10.0), "and the player wakes up")
			check(game.shot == 1 and here().distance_to(start) < 0.3 and p.is_unlocked("cell"), "back at the start, with the door still unlocked")
			game.guards.clear()  # the rest is about the building
			await rest()
	check(left_over.is_empty(), "everything on floor %d is done, %.0f m of walking" % [number, walked])

	await create_timer(1.5).timeout
	game.guards.append_array(guards)
	if number > 1:
		return
	game.guards.clear()


## Takes the stairs to floor `n`, by walking on one flight and jumping down the other.
func descend(n: int) -> void:
	var s: Stairs = game.level.stairs_at("exit")
	game.guards.clear()
	await walk_to(s.world(Vector2(0, -0.8)))
	await open_door("exit")
	for q: Vector2 in [Vector2(0, 0.9), Vector2(-0.7, 1.1), Vector2(-0.7, 4.5)]:
		await stroll(q)
	check(game.level.number == n and game.storeys.size() == n and game.guards.size() == 4 - n, "on the stairs to floor %d, with %d guards there" % [n, 4 - n])
	check(game.shot == 0 and not game.level.is_open("entry") and absf(game.walker.ground - 1.65) < 0.05, "halfway down, with new chances")
	await stroll(Vector2(0.7, 4.5))
	s = game.level.stairs_at("entry")
	var to := s.world(Vector2(0.7, 1.4))
	right.aim.look_at_from_position(game.camera.global_position + Vector3(0, -0.3, 0), Vector3(to.x, 1.4, to.y))
	right.stick = Vector2(0, 1)
	await frames(3)
	right.stick = Vector2.ZERO
	await frames(2)
	check(game.walker.ground < 0.7, "jumps down the other flight, to %.1f m" % game.walker.ground)
	await rest()
	await stroll(Vector2(0.7, 0.9))
	await stroll(Vector2(0, 0.9))
	check(absf(game.walker.ground) < 0.01 and absf(game.camera.global_position.y - 1.6) < 0.05, "and stands on floor %d" % n)
	game.guards.clear()
	await open_door("entry")
	check(game.level.is_open("entry"), "opens the door to it")
	await stroll(Vector2(0, -0.9))
	check(room() == game.level.door("entry").rooms[0], "and walks in")


## Walks straight to a spot on the stairs, given in their own space.
func stroll(q: Vector2) -> void:
	for i in 900:
		var s: Stairs = game.walker.stairs if game.walker.stairs else game.level.stairs_at("entry" if game.level.stairs_at("entry") and here().distance_to(game.level.stairs_at("entry").at) < 6.0 else "exit")
		var to := s.world(q)
		if here().distance_to(to) < 0.06:
			break
		game.camera.look_at(Vector3(to.x, game.camera.global_position.y, to.y))
		left.stick = Vector2(0, 0.5)
		await process_frame
	left.stick = Vector2.ZERO


## Types a server's address, and has it checked.
func address_page() -> void:
	var l: HeadsetLobby = game.lobby
	await click(l.link_button("server"))
	for c in "a.x-9":
		await click(l.letter(c))
	check(l.address == "a.x-9" and not l.letter("Forget").visible, "types an address")
	await click(l.letter("Save"))
	check(l._server_note.text != HeadsetLobby.SERVER_PAGE and Servers.saved() == "", "which is checked before it's kept")
	game._checker.cancel_request()
	for answer: Array in [["{\"app\":\"other\",\"v\":4}", "isn’t a Sneak"], ["{\"app\":\"sneak\",\"v\":1}", "another version"]]:
		game._on_server_checked(HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), answer[0].to_utf8_buffer())
		check(answer[1] in l._server_note.text and Servers.saved() == "", "turns down a server that %s" % answer[1])
	game._on_server_checked(HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), JSON.stringify({"app": "sneak", "v": ServerLink.PROTOCOL}).to_utf8_buffer())
	check(Servers.saved() == "wss://a.x-9" and l._pages.games.visible, "and keeps one that's right")
	Servers.forget()


func play() -> void:
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	Settings.comfort = false  # it walks with the stick
	left = game.hands[0]
	right = game.hands[1]
	for hand in game.hands:
		hand.simulated = true
	await rest()

	Servers.path = "user://test-server.cfg"
	Servers.forget()
	await address_page()
	check(await until(func() -> bool: return game.lobby.game_button(0).visible, 20.0), "finds the game")
	await click(game.lobby.game_button(0))
	check(await until(func() -> bool: return game.state == game.State.WAITING, 20.0), "is let in by the host, and waits")
	check(await until(func() -> bool: return game.state == game.State.PLAYING, 40.0), "the host starts the game, and the building comes in")
	var level: Level = game.level
	var p: Puzzles = game.puzzles
	check(level.number == 3 and game.storeys.size() == 3, "on floor 3 of 3")
	var cell: String = level.door("cell").rooms[0]
	check(room() == cell, "wakes up in the locked room")
	var guards: Array[Guard] = game.guards.duplicate()
	check(guards.size() == 1 and game.building.visible and not game.stage.visible, "with %d guards about" % guards.size())
	await rest()

	# Jumping with the right stick
	var start := here()
	var far := start
	for i in 16:
		var to := level.land(start, start + Vector2.from_angle(TAU * i / 16.0) * 1.6, Walker.RADIUS)
		if to.distance_to(start) > far.distance_to(start):
			far = to
	right.aim.look_at_from_position(Vector3(start.x, 1.3, start.y), Vector3(far.x, 0.0, far.y))
	right.stick = Vector2(0, 1)
	await frames(3)
	check(game.teleporter.aiming, "aims a jump")
	right.stick = Vector2.ZERO
	await frames(2)
	check(here().distance_to(start) > 0.5 and room() == cell, "and lands across the room, %.1f m away" % here().distance_to(start))
	await rest()

	# Mistakes
	var panel := p.gadget("panel", "power")
	var pad := p.gadget("keypad")
	await walk_to(stand_by(pad))
	await poke(p.button("cell.key1"))
	check(pad.typed == "", "the keypad is dead without power")
	await rest()
	await walk_to(stand_by(panel))
	await throw(panel)
	check(p.steps.is_empty(), "the wrong breakers don't do it")
	await rest()

	await cross(pad, start)
	for n: int in [2, 1]:
		await descend(n)
		await cross({}, start)
	var exit: Dictionary = game.level.door("exit")
	var way := Vector2(0, -1.0 if exit.out == "n" else 1.0)
	await walk_to(Vector2(exit.x, exit.z) - way * 0.7)
	await open_door("exit")
	game.camera.look_at(game.camera.global_position + Vector3(way.x, 0, way.y))
	left.stick = Vector2(0, 1)
	check(await until(func() -> bool: return game.state == game.State.OVER), "walks out")
	check(await until(func() -> bool: return "points" in game.lobby._title.text, 6.0), "the score comes: " + game.lobby._title.text)
	guards = kept
	left.stick = Vector2.ZERO
	game.guards.append_array(guards)
	await until(func() -> bool: return false, 0.3)
	print("DO again")
	check(await until(func() -> bool: return game.state == game.State.PLAYING and game.run == 2, 40.0), "the host starts another")
	check(game.puzzles.steps.is_empty() and game.shot == 0, "with a clean start")
	check(game.storeys.size() == 1 and game.level.number == 1 and game.guards.size() == 4 and game.level.door("cell") != {}, "with other options: one floor, four guards")
	await frames(20)
	check(game.guards.all(func(g: Guard) -> bool: return g.keen > 1.0 and not g.shows_view and not g._fan.visible), "sharp ones, without a red light")
	game._on_shot()
	await until(func() -> bool: return game.state != game.State.DOWN)
	check(game.state == game.State.OVER, "and one shot ends it")
	print("DO time")
	check(await until(func() -> bool: return game.state == game.State.PLAYING and game.run == 3, 40.0), "a third game has a time limit")
	game._since -= 545 * 1000
	game._watch_time()
	game._since -= 52 * 1000
	await frames(3)
	check(game.status.visible and "One minute left" in game.status.text, "says when a minute is left")
	game._since -= 60 * 1000
	await frames(3)
	check(game.state == game.State.OVER and game._time_up and "Time" in game.lobby._title.text, "and time runs out")
	await until(func() -> bool: return false, 0.4)
	print("END %d" % failed)
	quit(1 if failed else 0)
