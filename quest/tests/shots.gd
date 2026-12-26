extends SceneTree
## Pictures of the game without a headset, to check how it looks. Opens a window.
##   node tools/sample-floor.mjs folder
##   FLOOR=folder OUT=folder godot --xr-mode off --path quest --resolution 1200x900 --script res://tests/shots.gd

var game: Node3D
var out := OS.get_environment("OUT")
var floor_at := OS.get_environment("FLOOR")


func _initialize() -> void:
	shoot.call_deferred()


## ONLY=a,b takes just those.
func snap(file: String) -> void:
	var only := OS.get_environment("ONLY")
	if only != "" and not file in only.split(","):
		return
	for i in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(file + ".png"))


func look(from: Vector3, at: Vector3, fov := 75.0) -> void:
	game.camera.look_at_from_position(from, at)
	game.camera.fov = fov


## Puts a hand somewhere, pointing at something, with its fingers as given.
func hold(hand: Hand, at: Vector3, to: Vector3, pull := 0.0, squeeze := 0.0, thumb := true, up := Vector3.UP) -> void:
	hand.simulated = true
	hand.aim.look_at_from_position(at, to, up)
	hand.pull = pull
	hand.squeeze = squeeze
	hand.on_trigger = pull > 0.0
	hand.thumb_down = thumb
	hand.update(1.0)
	hand.light(game.building.light_at(at) if game.building else Vector3.ONE * 0.8)


## In front of a gadget, as someone would stand.
func face(g: Dictionary, away: float, up := 0.12, fov := 60.0) -> void:
	var node: Node3D = g.node
	look(node.global_transform * Vector3(0.12, up, away), node.global_position, fov)


func shoot() -> void:
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	root.msaa_3d = Viewport.MSAA_4X
	game.finder.stop()
	var at: Vector3 = game.LOBBY_AT + Vector3(0, 1.6, 0)
	look(at, at + Vector3(0, -0.15, -10))
	game.lobby.place(game.camera.global_transform)
	game.lobby.show_games([{"id": "a", "name": "Robin"}])
	await process_frame
	hold(game.hands[1], at + Vector3(0.2, -0.3, -0.4), at + Vector3(0.1, -0.1, -0.9))
	await snap("lobby")
	game.hands[1].visible = false
	game.lobby.show_page("server")
	game.lobby.address = "sneak.example.workers.dev"
	game.lobby._show()
	await snap("server")
	game.lobby.show_page("games")
	game.lobby.show_games([])
	game.lobby.show_note("sneak.example.workers.dev", "")
	await snap("none")

	var mission: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(floor_at.path_join("mission.json")))
	var before := Time.get_ticks_usec()
	game.run = 1
	print("built ", await game._begin({"run": 1, "rules": {}, "shot": 0, "seconds": 0, "mission": mission, "done": []}, FileAccess.get_file_as_bytes(floor_at.path_join("building.bin"))), " in %d ms" % ((Time.get_ticks_usec() - before) / 1000))
	game.status.visible = false
	game.set_process(false)
	game.laser.visible = false
	game.veil.visible = false
	mission = game.level.data
	var p: Puzzles = game.puzzles
	var right: Hand = game.hands[1]
	var left: Hand = game.hands[0]
	for h: Hand in game.hands:
		h.visible = false
		h.show_hint(false)
	for g in p._gadgets:
		g.node.visible = true
	var spawn := Level.to_place(mission.spawn.at) + Vector3(0, 1.6, 0)
	look(spawn, spawn + Vector3(0, -0.12, -1).rotated(Vector3.UP, deg_to_rad(mission.spawn.turn)), 85)
	await snap("cell")

	# Fingers at work
	var panel := p.gadget("panel", "power")
	var node: Node3D = panel.node
	face(panel, 0.75)
	right.visible = true
	var toggle: Vector3 = node.global_transform * Vector3(-0.04, -0.02, 0.05)
	hold(right, node.global_transform * Vector3(0.0, -0.06, 0.17), toggle, 0.0, 1.0)
	await snap("panel")
	hold(right, node.global_transform * Vector3(0.27, 0.0, 0.26), node.global_transform * Vector3(0.255, 0.1, 0.0), 1.0, 1.0)
	await snap("lever")
	var keypad := p.gadget("keypad", "door")
	p.steps.append("power")
	keypad.typed = "47"
	p._show_all()
	node = keypad.node
	face(keypad, 0.55)
	hold(right, node.global_transform * Vector3(0.04, -0.05, 0.13), node.global_transform * Vector3(0.0, 0.03, 0.03), 0.0, 1.0)
	await snap("keypad")
	var alarm := p.gadget("alarm")
	node = alarm.node
	face(alarm, 0.7)
	hold(right, node.global_transform * Vector3(0.03, -0.04, 0.2), node.global_transform * Vector3(0.0, 0.0, 0.03), 1.0, 0.0)
	var w: String = alarm.about.wires[2]
	p._lay(alarm, w, node.global_transform.affine_inverse() * right.pinch_at)
	await snap("alarm")

	# A card, on its desk and in the hand
	var card: Dictionary = p._gadgets.filter(func(g: Dictionary) -> bool: return g.type == "card")[0]
	node = card.node
	look(node.global_transform * Vector3(0.1, 0.75, 0.6), node.global_position, 65)
	right.visible = false
	await snap("card")
	right.visible = true
	left.visible = true
	var eye: Vector3 = game.camera.global_position
	hold(right, game.camera.global_transform * Vector3(0.12, -0.12, -0.42), game.camera.global_transform * Vector3(-0.1, 0.0, -0.8), 1.0, 0.0)
	var grip: Grip = p._cards[card.about.color].grip
	grip.take(right)
	grip.hold(right, 1.0)
	hold(left, game.camera.global_transform * Vector3(-0.14, -0.1, -0.42), game.camera.global_transform * Vector3(0.25, 0.05, -0.55), 0.0, 0.3)
	for c: String in p._cards:
		if c != card.about.color:
			p._hang(c)
	await snap("sleeve")
	grip.drop()
	left.visible = false
	right.visible = false
	for r in p._gadgets.filter(func(g: Dictionary) -> bool: return g.type == "reader").slice(0, 1):
		look(r.node.global_transform * Vector3(-0.7, 0.35, 1.6), r.node.global_transform * Vector3(-0.5, -0.05, 0), 80)
		await snap("reader")
		p._unlock(r.about.door)
		p._swing_door(r.about.door, p.level.hinges(r.about.door).wide * 0.7)
		await snap("reader-open")

	# A guard
	var hall: Array = mission.guards[0].path
	var a := Vector3(hall[0][0], 0, hall[0][1])
	var b := Vector3(hall[1][0], 0, hall[1][1])
	var way := (b - a).normalized()
	var g: Guard = game.guards[0]
	for other: Guard in game.guards:
		other.visible = other == g
	g.position = a + way * 4.5
	g.facing = atan2(way.x, way.z) + 0.25
	g._moving = 1.1
	g._animate(0.3)
	g.light(game.building.light_at(g.position))
	g._draw_fan(g.position)
	look(a + way * 0.3 + Vector3(0, 1.6, 0), g.position + Vector3(0, 1.1, 0), 75)
	g._moves.advance(0.45)
	game.hud.visible = true
	game.hud.hear(1.8, 0.55)
	game.hud.update(0.0, true)
	await snap("corridor")
	game.hud.visible = false
	g.mode = Guard.Mode.AIM
	g._moving = 0.0
	g.position = a + way * 2.6
	g.facing = g._toward(Vector2(a.x, a.z))
	g._animate(0.1)
	g._arms.raised = 1.0
	g._moves.advance(0.8)
	look(a + way * 0.3 + Vector3(0, 1.6, 0), g.position + Vector3(0, 1.25, 0), 60)
	await snap("aim")
	look(g.position + g.ahead() * 0.7 + g.ahead().cross(Vector3.UP) * 0.75 + Vector3(0, 1.5, 0), g.position + g.ahead() * 0.25 + Vector3(0, 1.3, 0), 65)
	await snap("gun")
	# The stairs down: the landing, the flight, and the next floor's landing
	var well: Stairs = game.level.stairs_at("exit")
	var eye_at := func(u: float, v: float, y: float) -> Vector3:
		var q := well.world(Vector2(u, v))
		return Vector3(q.x, y, q.y)
	p._unlock("exit")
	p._swing_door("exit", p.level.hinges("exit").wide)
	look(eye_at.call(0, -1.6, 1.6), eye_at.call(-0.15, 3, 0.7), 80)
	await snap("stairs-door")
	look(eye_at.call(-0.5, 0.5, 1.6), eye_at.call(-0.7, 3.5, -0.9), 85)
	await snap("stairs-down")
	look(eye_at.call(0.65, 4.6, -0.05), eye_at.call(0.4, 0.5, -2.4), 85)
	await snap("stairs-turn")
	p.shut("exit")
	game.walker.stairs = well
	game._go_down()
	well = game.level.stairs_at("entry")
	game.status.visible = false
	look(eye_at.call(0.8, 1.7, 1.75), eye_at.call(-0.5, 0.7, 0.9), 85)
	await snap("landing")
	look(eye_at.call(0.75, 0.45, 1.6), eye_at.call(-0.75, 1.6, 0.75), 85)
	await snap("blocked")
	print("draw calls %d, triangles %d" % [Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)])
	quit()
