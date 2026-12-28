extends "res://tests/shots.gd"
## The pictures on the project page. tools/make-page.mjs says how to take them. Where the
## first six are taken from is also in docs/index.html.


func take(file: String) -> void:
	game.status.visible = false
	await snap(file)


func light_up(g: Guard) -> void:
	g.visible = true
	g.light(game.building.light_at(g.position))


func shoot() -> void:
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	root.msaa_3d = Viewport.MSAA_8X
	game.finder.stop()
	var mission: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(floor_at.path_join("mission.json")))
	game.run = 1
	await game._begin({"run": 1, "rules": {}, "shot": 0, "seconds": 0, "mission": mission, "done": []}, FileAccess.get_file_as_bytes(floor_at.path_join("building.bin")))
	game.set_process(false)
	game.laser.visible = false
	game.veil.visible = false
	var p: Puzzles = game.puzzles
	var right: Hand = game.hands[1]
	for h: Hand in game.hands:
		h.visible = false
		h.show_hint(false)
	for g in p._gadgets:
		g.node.visible = true
	for s in game.storeys[0].lights.switches:
		s.node.visible = true
	for g: Guard in game.guards:
		g.visible = false
	var walker: Guard = game.guards[0]
	var sitter: Guard = game.guards[1]

	# Where it starts
	look(Vector3(24.9, 1.6, 1.0), Vector3(21.0, 1.2, 4.4), 78)
	await take("start")

	# A guard on the round, coming closer
	walker.position = Vector3(18.6, 0, 5.94)
	walker.facing = atan2(-1, 0) + 0.12
	walker._moving = 1.1
	walker._animate(0.3)
	walker._moves.advance(0.45)
	light_up(walker)
	walker._draw_fan(walker.position)
	look(Vector3(23.6, 1.5, 6.0), Vector3(18.6, 1.05, 5.94), 70)
	await take("corridor")

	# The one who nods off
	light_up(sitter)
	for i in 160:
		sitter._moves.advance(0.02)
		sitter._time += 0.02
		sitter.asleep = true
		sitter._doze(0.02)
	sitter._draw_fan(sitter.position)
	look(Vector3(23.2, 1.55, 14.3), sitter.position + Vector3(0, 0.85, 0), 62)
	await take("asleep")
	sitter.visible = false

	# Rooms
	walker.visible = false
	var c: Captive = game.captive
	c.light(game.building.light_at(c.position))
	for i in 60:
		c._moves.advance(0.02)
	look(Vector3(0.6, 1.6, 0.7), Vector3(2.7, 0.65, 3.6), 75)
	await take("captive")
	look(Vector3(14.5, 1.65, 15.7), Vector3(18.4, 0.6, 19.3), 85)
	await take("breakroom")
	look(Vector3(24.6, 1.6, 16.4), Vector3(21.6, 1.05, 20.2), 80)
	await take("exit")

	# What the papers are for
	var panel := p.gadget("panel", "power")
	var node: Node3D = panel.node
	right.visible = true
	face(panel, 0.72, 0.1, 58)
	hold(right, node.global_transform * Vector3(0.0, -0.06, 0.17), node.global_transform * Vector3(-0.04, -0.02, 0.05), 0.0, 1.0)
	await take("panel")
	var alarm := p.gadget("alarm")
	node = alarm.node
	face(alarm, 0.66, 0.1, 60)
	var w: String = alarm.about.order[0]
	var side: float = (alarm.about.wires.find(w) - 2) * 0.09
	hold(right, node.global_transform * Vector3(side + 0.03, -0.04, 0.2), node.global_transform * Vector3(side, 0.0, 0.03), 1.0, 0.0)
	p._lay(alarm, w, node.global_transform.affine_inverse() * right.pinch_at)
	await take("alarm")
	right.visible = false
	for g in p._gadgets:
		if g.type == "sign" and g.about.of == "gate2" and int(g.about.n) == 2:
			look(g.node.global_transform * Vector3(0.5, 0.05, 1.25), g.node.global_transform * Vector3(0.12, 0, 0), 55)
			await take("sign")

	# Guards have lives
	walker.position = Vector3(17.2, 0, 5.94)
	walker._draw_fan(walker.position)
	walker.carry("yellow")
	walker._moves.advance(0.4)
	walker._animate(0.02)
	light_up(walker)
	look(walker.position - walker.ahead() * 1.15 + walker.ahead().cross(Vector3.UP) * 0.25 + Vector3(0, 1.3, 0), walker.position + Vector3(0, 1.05, 0), 62)
	await take("pocket")
	walker.drop_card()
	walker.smoking = true
	for i in 90:
		walker._doze(0.02)
	look(walker.position + walker.ahead() * 0.95 + walker.ahead().cross(Vector3.UP) * 0.6 + Vector3(0, 1.6, 0), walker.position + Vector3(0, 1.42, 0), 62)
	await take("smoke")
	walker.visible = false

	# The computer's cameras
	var pc: Computer = game.computers[0]
	pc.light()
	for g: Guard in game.guards:
		g.visible = true
	pc.desktop.page = "desktop"
	pc.desktop._start("eyespy")
	pc._view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	for i in 4:
		pc.desktop.queue_redraw()
		await process_frame
	look(pc.global_transform * Vector3(-0.06, 0.32, 0.5), pc.global_transform * Vector3(0.0, 0.2, 0), 65)
	await take("computer")
	quit()
