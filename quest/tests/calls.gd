extends "res://tests/shots.gd"
## How much there is to draw, from the middle of every room and corridor, looking four
## ways. Used like shots.gd. A Quest 2 is comfortable below about 200 calls and 300,000
## triangles.


func shoot() -> void:
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	game.finder.stop()
	var mission: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(floor_at.path_join("mission.json")))
	game.run = 1
	await game._begin({"run": 1, "rules": {}, "shot": 0, "seconds": 0, "mission": mission, "done": []}, FileAccess.get_file_as_bytes(floor_at.path_join("building.bin")))
	var worst := 0
	var most := 0
	for z: Dictionary in game.level.data.zones:
		var r: Array = z.rects[0]
		var here := 0
		for turn in 4:
			for g: Guard in game.guards:
				g.set_process(false)
			look(Vector3(r[0] + r[2] / 2.0, 1.6, r[1] + r[3] / 2.0), Vector3(r[0] + r[2] / 2.0, 1.3, r[1] + r[3] / 2.0) + Vector3(0, 0, -3).rotated(Vector3.UP, turn * PI / 2.0), 95)
			for i in 2:
				await process_frame
			await RenderingServer.frame_post_draw
			here = maxi(here, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
			most = maxi(most, Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
		worst = maxi(worst, here)
		print("%s: %d calls" % [z.id, here])
	print("worst: %d draw calls, %d triangles" % [worst, most])
	quit()
