extends "res://tests/shots.gd"
## Pictures of what can be moved, found, switched, hacked and freed. Used like shots.gd.


func near(at: Vector3, from: Vector3, up := 1.5, fov := 70.0) -> void:
	look(at + from + Vector3(0, up, 0), at + Vector3(0, up * 0.55, 0), fov)


## Looks at somebody from the nearest free place to `want` (seen from them, -z ahead).
func see(who: Vector3, facing: float, want: Vector3, high: float, fov := 60.0) -> void:
	for turn: float in [0, 0.3, -0.3, 0.6, -0.6, 0.9, -0.9, 1.2, -1.2, 1.6, -1.6, 2.0, -2.0, 2.6, -2.6, 3.1]:
		var from := who + want.rotated(Vector3.UP, facing + turn)
		if game.level.strike(who + Vector3(0, high, 0), from + (from - who) * Vector3(1, 0, 1) * 0.2).is_empty():
			look(from, who + Vector3(0, high, 0), fov)
			return
	print("no free view of ", who)


func shoot() -> void:
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	root.msaa_3d = Viewport.MSAA_4X
	game.finder.stop()
	var mission: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(floor_at.path_join("mission.json")))
	game.run = 1
	await game._begin({"run": 1, "rules": {}, "shot": 0, "seconds": 0, "mission": mission, "done": []}, FileAccess.get_file_as_bytes(floor_at.path_join("building.bin")))
	game.status.visible = false
	game.set_process(false)
	game.veil.visible = false
	var level: Level = game.level
	var right: Hand = game.hands[1]
	var left: Hand = game.hands[0]
	for h: Hand in game.hands:
		h.visible = false
		h.show_hint(false)
	for g in game.puzzles._gadgets:
		g.node.visible = true
	for s in game.storeys[0].lights.switches:
		s.node.visible = true

	# Rooms, with the lamps on and off
	var sides := {}
	for name: String in ["Open office", "Office", "Break room", "Meeting room", "Archive", "Lobby"]:
		for r: Dictionary in level.data.rooms:
			if r.name == name and not sides.has(name):
				sides[name] = r
	var n := 0
	for name: String in sides:
		var r: Array = sides[name].r
		look(Vector3(r[0] + 0.4, 1.65, r[1] + 0.5), Vector3(r[0] + r[2] * 0.75, 0.6, r[1] + r[3] * 0.8), 85)
		await snap("room%d" % n)
		if n == 0:
			var z: int = game.building.zone_at(Vector2(r[0] + r[2] / 2.0, r[1] + r[3] / 2.0))
			game.building.dim(z, 1.0)
			game.things.relight()
			game.puzzles.relight()
			game.things.update(0.01, Vector3.ZERO)
			await snap("room0-dark")
			game.building.dim(z, 0.0)
			game.things.relight()
			game.puzzles.relight()
		n += 1
	for z: Dictionary in level.data.zones:
		if z.id == "hall1":
			var r: Array = z.rects[0]
			look(Vector3(r[0] + 1.0, 1.65, r[1] + r[3] * 0.4), Vector3(r[0] + 7.0, 0.7, r[1] + r[3] * 0.5), 85)
			await snap("hall")
			look(Vector3(r[0] + r[2] - 1.0, 1.65, r[1] + r[3] * 0.4), Vector3(r[0] + r[2] - 7.0, 0.7, r[1] + r[3] * 0.5), 85)
			await snap("hall2")
	var sw: Dictionary = game.storeys[0].lights.switches[0]
	look(sw.node.global_transform * Vector3(0.35, 0.3, 0.9), sw.node.global_position, 60)
	await snap("switch")

	# Someone at a post, awake and asleep
	for g: Guard in game.guards:
		g.visible = false
	for g: Guard in game.guards:
		if g.post.is_empty():
			continue
		g.visible = true
		g.light(game.building.light_at(g.position))
		for part in 2:
			for i in 160:
				g._moves.advance(0.02)
				g._time += 0.02
				g.asleep = part == 1
				g._doze(0.02)
			g._draw_fan(g.position)
			see(g.position, g.facing, Vector3(0.9, 1.5, -1.6), 0.95)
			await snap(["seated", "asleep"][part])
			see(g.position, g.facing, Vector3(1.7, 1.2, -0.2), 0.8)
			await snap(["seated-side", "asleep-side"][part])
		g.visible = false
		break
	var walker: Guard = game.guards.filter(func(g: Guard) -> bool: return g.post.is_empty())[0]
	walker.visible = true
	walker.position = Level.to_place([walker._path[0].x, 0, walker._path[0].y])
	walker.light(game.building.light_at(walker.position))
	if walker.card == "":
		walker.carry("green")
	walker._moves.advance(0.4)
	walker._animate(0.02)
	see(walker.position, walker.facing, Vector3(0.3, 1.3, 0.9), 0.95, 50)
	await snap("pocket")
	walker.smoking = true
	for i in 90:
		walker._doze(0.02)
	look(walker.position + walker.ahead() * 0.9 + walker.ahead().cross(Vector3.UP) * 0.6 + Vector3(0, 1.65, 0), walker.position + Vector3(0, 1.5, 0), 60)
	await snap("smoke")
	walker.visible = false

	# The captive
	var c: Captive = game.captive
	c.light(game.building.light_at(c.position))
	for i in 60:
		c._moves.advance(0.02)
	var to := Vector3(-sin(c._facing), 0, -cos(c._facing))
	look(c.position + to * 1.5 + to.cross(Vector3.UP) * 0.7 + Vector3(0, 1.45, 0), c.position + Vector3(0, 0.8, 0), 60)
	await snap("captive")
	look(c.position - to * 1.2 + to.cross(Vector3.UP) * 0.9 + Vector3(0, 1.5, 0), c.position + Vector3(0, 0.85, 0), 60)
	await snap("captive-back")
	look(c.position + to * 1.6 + Vector3(0, 0.7, 0), c.position + Vector3(0, 0.6, 0), 60)
	await snap("captive-front")
	look(c.position + to * 0.5 + Vector3(0, 2.1, 0), c.position + to * 0.4, 60)
	await snap("captive-top")
	c._loosen(c.ropes[0])
	c._loosen(c.ropes[0])
	await create_timer(1.2).timeout
	for i in 100:
		c.update(0.02, game.camera.global_position)
		c._moves.advance(0.02)
	look(c.position + to * 1.5 + to.cross(Vector3.UP) * 0.7 + Vector3(0, 1.6, 0), c.position + Vector3(0, 1.1, 0), 65)
	await snap("captive-free")

	# The Grab menu
	var spawn := Level.to_place(level.data.spawn.at) + Vector3(0, 1.6, 0)
	look(spawn, spawn + Vector3(0, -0.25, -1).rotated(Vector3.UP, deg_to_rad(level.data.spawn.turn)), 70)
	game.puzzles.steps.append("card-" + level.data.carry.color)
	for f: Dictionary in level.data.finds:
		f.level = level
		game.bag.append(f)
	for look_like in 4:
		game.bag.append({"k": "trophy", "look": look_like, "id": "t%d" % look_like})
	for k in ["key", "wad", "mug"]:
		game.bag.append({"k": k})
	left.visible = true
	hold(left, game.camera.global_transform * Vector3(-0.3, -0.25, -0.35), game.camera.global_transform * Vector3(-0.2, -0.1, -0.9), 0.0, 1.0)
	left.gripping = true
	game._open_pad(left)
	game.pad.show_clock("7:42")
	await snap("pad")
	game.pad._show("settings")
	await snap("pad-settings")
	game.pad.close()
	left.visible = false

	# Things in the hand
	right.visible = true
	var held := func(item: Dictionary) -> void:
		hold(right, game.camera.global_transform * Vector3(0.06, -0.14, -0.33), game.camera.global_transform * Vector3(0.0, -0.05, -0.8), 1.0, 0.0)
		var t: Thing = game.things.give(item, right)
		for i in 60:  # it's a body, and moves with the steps of physics
			right.holding.hold(right, 1.0 / 72.0)
			await physics_frame
		await snap("held-" + item.k)
		right.holding.on_drop = Callable()
		right.holding.drop()
		game.things.remove(t)
	for f: Dictionary in level.data.finds:
		await held.call(f)
	await held.call({"k": "key"})
	right.visible = false

	# The computer
	game.status.visible = false
	var pc: Computer = game.computers[0]
	pc.light()
	look(pc.global_transform * Vector3(0.05, 0.5, 0.75), pc.global_transform * Vector3(0.0, 0.17, 0), 65)
	await snap("pc-login")
	pc.desktop.page = "desktop"
	pc.desktop.queue_redraw()
	await snap("pc-desktop")
	pc.desktop._start("file:1")
	pc.desktop.queue_redraw()
	await snap("pc-file")
	pc.desktop._start("eyespy")
	for g: Guard in game.guards:
		g.visible = true
	pc._view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	pc.desktop.queue_redraw()
	look(pc.global_transform * Vector3(-0.06, 0.32, 0.45), pc.global_transform * Vector3(-0.06, 0.27, 0), 65)
	await process_frame
	await process_frame
	pc.desktop.queue_redraw()
	await snap("pc-eyespy")
	pc.desktop.cursor = pc.desktop.where("camera:1")
	pc.desktop.click()
	await process_frame
	await process_frame
	pc.desktop.queue_redraw()
	await snap("pc-eyespy2")

	# Screens with pictures, and a telephone that rings
	var i := 0
	for s: Dictionary in level.data.screens.slice(0, 4):
		var at := Level.to_place(s.at)
		look(at + Vector3(sin(s.turn), 0.12, cos(s.turn)) * 0.75, at, 60)
		await snap("screen%d" % i)
		i += 1
	var id: String = level.data.phones[0].id
	var spot: Dictionary = game.office.spot(id)
	game.office.ring(id, spot)
	near(spot.at - Vector3(0, 0.3, 0), Vector3(spot.stand.x - spot.at.x, 0, spot.stand.y - spot.at.z), 0.9, 60)
	await snap("phone")
	print("draw calls %d, triangles %d" % [Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)])
	quit()
