extends SceneTree
## Pictures of the game without a headset, to check how it looks. Opens a window.
##   OUT=folder godot --xr-mode off --path quest --resolution 1200x900 --script res://tests/shots.gd

const MISSION := {
	"panel": {"tag": "K4", "start": [true, false, false, true, false, true], "want": [true, true, false, false, false, false]},
	"signs": [1, 5, 7, 9], "code": "1234", "card": "103",
	"alarm": {"model": "AX-17", "wires": ["blue", "white", "red", "black", "yellow"], "order": ["red", "blue", "white"]},
}

var game: Node3D
var out := OS.get_environment("OUT")


func _initialize() -> void:
	shoot.call_deferred()


func snap(file: String) -> void:
	for i in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(file + ".png"))


func look(from: Vector3, at: Vector3, fov := 75.0) -> void:
	game.camera.look_at_from_position(from, at)
	game.camera.fov = fov


func hold(hand: Hand, at: Vector3, to: Vector3) -> void:
	hand.simulated = true
	hand.aim.look_at_from_position(game.camera.global_transform * at, to)


func shoot() -> void:
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	root.msaa_3d = Viewport.MSAA_4X
	game.finder.stop()
	look(Vector3(14, 1.6, 40), Vector3(14, 1.45, 30))
	game.lobby.place(game.camera.global_transform)
	game.lobby.show_games([{"id": "a", "name": "Robin"}])
	hold(game.hands[1], Vector3(0.2, -0.25, -0.4), Vector3(14.1, 1.52, 39.1))
	await snap("lobby")
	game.lobby.show_ready("You’re in", "The people with phones have the plans of the building. Talk to them the whole time, you can’t get out alone.\n\nThe host starts the game on their phone.")
	await snap("ready")

	game._begin({"run": 1, "shot": 0, "seconds": 0, "mission": MISSION, "done": []})
	game.status.visible = false
	game.set_process(false)
	game.laser.visible = false
	game.veil.visible = false
	look(Vector3(4.3, 1.6, 4.2), Vector3(0.6, 1.1, 1.2))
	await snap("cell")
	look(Vector3(2.2, 1.6, 1.2), Vector3(3.1, 1.2, 5))
	hold(game.hands[1], Vector3(0.2, -0.3, -0.45), Vector3(3.55, 1.3, 4.9))
	hold(game.hands[0], Vector3(-0.25, -0.35, -0.4), Vector3(1.5, 1.0, 4.9))
	await snap("cell-door")
	game.hands[0].visible = false
	game.hands[1].visible = false
	look(Vector3(0.95, 1.5, 2.6), Vector3(0, 1.35, 2.6))
	await snap("panel")
	look(Vector3(3.55, 1.45, 4.1), Vector3(3.55, 1.3, 5))
	await snap("keypad")

	var g: Guard = game.guards[0]
	g.position = Vector3(8.5, 0, 6.2)
	g.facing = PI / 2.0 + 0.2
	g._stride = 1.0
	g._moving = 1.15
	for i in 30:
		g._animate(0.004)
	g._draw_fan(g.position)
	look(Vector3(3.2, 1.6, 6.5), Vector3(9, 1.2, 6.2))
	await snap("corridor")
	g.mode = Guard.Mode.AIM
	g._moving = 0.0
	g.facing = g._toward(Vector2(6.4, 6.6))
	for i in 60:
		g._animate(0.03)
	look(Vector3(6.4, 1.6, 6.6), Vector3(8.5, 1.35, 6.2), 60)
	await snap("aim")
	game.veil._hole = 0.4
	game.veil._tint = Color(0.9, 0.04, 0.02, 0.8)
	for i in 20:
		game.veil.update(0.05, 0.0, 0.8, false)
	await snap("danger")
	game.veil.visible = false
	var b: Guard = game.guards[1]
	b.position = Vector3(10, 0, 8.1)
	b.facing = -PI / 2.0
	b._animate(0.01)
	b._draw_fan(b.position)
	look(Vector3(3.2, 1.6, 10.6), Vector3(12, 0.9, 9.6))
	await snap("office")
	look(Vector3(7.1, 0.95, 10.6), Vector3(10.4, 1.3, 8.2))
	await snap("crouched")
	look(Vector3(14.3, 1.5, 0.75), Vector3(14.45, 0.75, 1.7))
	await snap("card")
	look(Vector3(25, 1.5, 19.9), Vector3(25, 1.35, 21))
	await snap("alarm")
	look(Vector3(8.6, 1.6, 17), Vector3(11.6, 1.1, 21))
	await snap("lobby107")
	print("draw calls %d, triangles %d" % [Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)])
	quit()
