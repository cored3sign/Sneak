extends SceneTree
## Plays a whole game against a local server with made-up controller input: finds the
## game, is let in, solves everything, is shot, drops the connection, and walks out.
## Run with tools/test-quest.sh.

var game: Node3D
var left: Hand
var right: Hand
var failed := 0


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


## Points from half a metre and pulls the trigger.
func click(button: RayButton) -> void:
	var from := button.global_transform * Vector3(0.05, 0.1, 0.5)
	right.aim.look_at_from_position(from, button.global_position, Vector3.UP if absf(button.global_basis.z.y) < 0.9 else Vector3.FORWARD)
	right.pull = 0.0
	await create_timer(0.3).timeout
	right.pull = 1.0
	await frames(2)
	right.pull = 0.0
	await frames(2)


## Pushes the fingertip through a button.
func poke(button: RayButton) -> void:
	right.pull = 0.0
	right.aim.global_basis = button.global_basis
	await create_timer(0.3).timeout
	for i in 24:
		var d := 0.05 if i < 10 else 0.05 - (i - 9) * 0.006
		right.aim.global_position = button.global_transform * Vector3(0, 0, d) - right.aim.global_basis * Hand.TIP
		await process_frame
	right.aim.global_position += button.global_basis.z * 0.2
	await frames(2)


## Walks there with the stick, around the furniture.
func walk_to(to: Vector2) -> bool:
	var at := func() -> Vector2: return Vector2(game.camera.global_position.x, game.camera.global_position.z)
	for corner in game.level.way(at.call(), to):
		var steps := 0
		while at.call().distance_to(corner) > 0.15 and steps < 60000 and game.state == game.State.PLAYING:
			var c := Vector3(corner.x, game.camera.global_position.y, corner.y)
			game.camera.look_at(c)
			left.stick = Vector2(0, 1)
			steps += 1
			await process_frame
	left.stick = Vector2.ZERO
	return at.call().distance_to(to) < 0.6


func play() -> void:
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	left = game.hands[0]
	right = game.hands[1]
	for hand in game.hands:
		hand.simulated = true
	right.aim.position = Vector3(0.2, 1.3, -0.2)
	left.aim.position = Vector3(-0.2, 1.0, 0.2)

	check(await until(func() -> bool: return game.lobby.game_button(0).visible), "finds the game")
	await click(game.lobby.game_button(0))
	check(await until(func() -> bool: return game.state == game.State.WAITING), "is let in by the host, and waits")
	check(await until(func() -> bool: return game.state == game.State.PLAYING), "the host starts the game")
	check(game.level.room_at(Vector2(game.camera.global_position.x, game.camera.global_position.z)) == "101", "wakes up in the storage room")
	var guards: Array[Guard] = game.guards.duplicate()
	var mission: Dictionary = game.puzzles._mission

	# Jumping with the right stick
	await frames(3)
	right.aim.look_at_from_position(Vector3(2.4, 1.3, 2.6), Vector3(0.9, 0.3, 2.6))
	right.stick = Vector2(0, 1)
	await frames(3)
	check(game.teleporter.aiming, "aims a jump")
	right.stick = Vector2.ZERO
	await frames(2)
	check(game.camera.global_position.x < 1.8 and game.camera.global_position.x > 0.2, "and lands across the room")

	# The fuse panel
	var p: Puzzles = game.puzzles
	check(await walk_to(Vector2(0.7, 2.6)), "walks to the fuse panel")
	await poke(p.button("key1"))
	check(p.typed == "", "the keypad is dead without power")
	await poke(p.button("switch"))
	check(p.steps.is_empty(), "the wrong breakers don't do it")
	for i in 6:
		if mission.panel.want[i] != p._on[i]:
			await poke(p.button("breaker%d" % i))
	await click(p.button("switch"))
	check(p.steps == ["power"], "the right ones do")

	# The keypad
	check(not await walk_to(Vector2(2.5, 6.0)), "the door is still locked")
	await walk_to(Vector2(3.5, 4.3))
	for d in "0000" if mission.code != "0000" else "1111":
		await poke(p.button("key" + d))
	check(p.typed == "" and not "door" in p.steps, "a wrong code is refused")
	for d: String in mission.code:
		await poke(p.button("key" + d))
	check("door" in p.steps, "the code opens the door")

	# Being shot
	await create_timer(1.5).timeout
	for g in guards:
		g.position = Vector3(6.0, 0, 6.2)
		g.facing = PI / 2.0
	await walk_to(Vector2(2.6, 6.2))
	check(await until(func() -> bool: return game.state == game.State.DOWN, 10.0), "a guard shoots")
	check(await until(func() -> bool: return game.state == game.State.PLAYING, 10.0), "and the player wakes up")
	check(game.shot == 1 and game.level.room_at(Vector2(game.camera.global_position.x, game.camera.global_position.z)) == "101" and "door" in p.steps, "back in storage, with the door still open")
	game.guards.clear()  # the rest is about the building

	# Dropping the connection while taking the card
	var card: Array = game.level.data.spots.cards[mission.card]
	print("DO drop")
	await until(func() -> bool: return not game.link.is_open())
	check(await walk_to(Vector2(card[0] - 0.4, card[2] + (0.8 if mission.card == "108" else -0.8))), "walks to office %s" % mission.card)
	await click(p.button("card"))
	check("card" in p.steps, "takes the keycard while offline")
	check(await until(func() -> bool: return game.link.is_open(), 12.0), "reconnects")

	# Leaving too early, the alarm, and out
	check(await walk_to(Vector2(12, 20.2)), "walks to the exit")
	await click(p.button("reader"))
	check(not "opened" in p.steps, "the exit stays shut while the alarm is on")
	check(await walk_to(Vector2(25, 20.3)), "walks to the server room")
	game.guards.append_array(guards)
	var wrong: String = mission.alarm.wires.filter(func(w: String) -> bool: return w != mission.alarm.order[0])[0]
	await click(p.button("wire" + wrong))
	check(guards.all(func(g: Guard) -> bool: return g.mode == Guard.Mode.SEARCH), "a wrong wire calls the guards")
	game.guards.clear()
	for w: String in mission.alarm.order:
		await click(p.button("wire" + w))
	check("alarm" in p.steps, "the right wires turn the alarm off")
	await walk_to(Vector2(12, 20.2))
	await click(p.button("reader"))
	await create_timer(1.5).timeout
	check("opened" in p.steps, "the card opens the exit")
	game.camera.look_at(game.camera.global_position + Vector3(-1, 0, 0))
	while game.camera.global_position.x > 11.0:
		left.stick = Vector2(0, 1)
		await process_frame
	game.camera.look_at(game.camera.global_position + Vector3(0, 0, 1))
	check(await until(func() -> bool: return game.state == game.State.OVER), "walks out")
	left.stick = Vector2.ZERO
	game.guards.append_array(guards)
	print("DO again")
	check(await until(func() -> bool: return game.state == game.State.PLAYING and game.run == 2), "the host starts another")
	check(game.puzzles.steps.is_empty() and game.shot == 0, "with a clean start")
	for i in 3:
		game._on_shot()
		await until(func() -> bool: return game.state != game.State.DOWN)
	check(game.state == game.State.OVER, "three shots end it")
	await until(func() -> bool: return false, 0.4)
	print("END %d" % failed)
	quit(1 if failed else 0)
