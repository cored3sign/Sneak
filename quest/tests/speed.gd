extends SceneTree
## How long each part of a frame takes, without drawing. FLOOR is a folder that
## tools/sample-floor.mjs has filled. A Quest 2 is about eight times slower than a laptop.

const FRAMES := 400


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var game: Node3D = load("res://main.tscn").instantiate()
	root.add_child(game)
	game.finder.stop()
	var at := OS.get_environment("FLOOR")
	var mission: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(at.path_join("mission.json")))
	game.run = 1
	var t0 := Time.get_ticks_usec()
	await game._begin({"run": 1, "rules": {}, "shot": 0, "seconds": 0, "mission": mission, "done": []}, FileAccess.get_file_as_bytes(at.path_join("building.bin")))
	print("built in %d ms" % ((Time.get_ticks_usec() - t0) / 1000))
	game.set_process(false)
	for hand: Hand in game.hands:
		hand.simulated = true
	game.hands[0].stick = Vector2(0, 0.7)
	var head: Vector3 = game.camera.global_position
	var dt := 1.0 / 72.0
	var parts := {
		"hands": func() -> void:
			for hand: Hand in game.hands:
				hand.update(dt),
		"things.aim": func() -> void: game.things.aim(),
		"use hands": func() -> void: game._use_hands(dt),
		"walker": func() -> void: game.walker.update(dt, game.origin, game.camera, game.hands[0].stick, Vector2.ZERO, game.level),
		"things": func() -> void: game.things.update(dt, head),
		"lights, office": func() -> void:
			game.storeys[0].lights.update(dt, head)
			game.office.update(dt, head),
		"computers": func() -> void:
			for c: Computer in game.computers:
				c.update(dt, head),
		"watch": func() -> void: game.watch.update(dt),
		"guards": func() -> void:
			for g: Guard in game.guards:
				g.update(dt, head, false, true),
		"guards' light": func() -> void:
			for g: Guard in game.guards:
				g.light(game.building.light_at(g.position), dt),
		"captive": func() -> void:
			if game.captive:
				game.captive.update(dt, head),
		"puzzles": func() -> void: game.puzzles.update(dt, head),
		"hud": func() -> void: game.hud.update(dt, false),
	}
	var spent := {}
	var worst := {}
	for i in FRAMES:
		for p: String in parts:
			var before := Time.get_ticks_usec()
			parts[p].call()
			var took := Time.get_ticks_usec() - before
			spent[p] = spent.get(p, 0) + took
			worst[p] = maxi(worst.get(p, 0), took)
		if i % 20 == 0:
			await process_frame
	var all := 0
	for p: String in parts:
		all += spent[p]
		print("%-16s %6.3f ms   at most %6.2f" % [p, spent[p] / 1000.0 / FRAMES, worst[p] / 1000.0])
	print("%-16s %6.3f ms" % ["all", all / 1000.0 / FRAMES])
	quit()
