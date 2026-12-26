extends Node3D
## Sneak for Quest.
##
## Flow: the menu (find a game, be let in) -> wait for the host to start -> play, until
## out or shot three times -> wait for the host to start again.
## The headset runs the building and the guards. The server makes a new building and its
## puzzles every time, keeps the score, and tells the phones what has been done, never
## where anyone is.

const REFRESH_RATE := 90.0
const DOWN_SECONDS := 2.6  # on the floor after being shot
const KEEN := {"calm": 0.6, "normal": 1.0, "sharp": 1.6}  # how fast guards notice things
const DOOR_NOISE := 2.2  # metres that a door swinging open or shut can be heard
const NUMBERS := ["No", "One", "Two", "Three", "Four", "Five"]

const LOBBY_AT := Vector3(14, 0, 60)  # far from any building

enum State { LOBBY, CONNECTING, WAITING, LOADING, PLAYING, DOWN, OVER }

var state := State.LOBBY
var level := Level.new()  # the floor the player is on; so are the next ones
var origin := XROrigin3D.new()
var camera := XRCamera3D.new()
var building: Building
var puzzles: Puzzles
var guards: Array[Guard] = []
var things: Things
var watch: Watch
var office: Office
var captive: Captive
var computers: Array[Computer] = []
var storeys: Array[Dictionary] = []  # this floor and those below, see _add_storey()
var wells: Array[Stairwell] = []
var extras: Array[Guard] = []  # they only stand around in the menu
var stage := Node3D.new()  # the floor of the menu
var hands: Array[Hand] = []
var walker := Walker.new()
var teleporter := Teleporter.new()
var veil := Veil.new()
var hud := Hud.new()
var sounds := Sounds.new()
var link := ServerLink.new()
var finder := GameFinder.new()
var lobby := HeadsetLobby.new()
var pad := Pad.new()
var status := Label3D.new()
var laser: MeshInstance3D

var run := 0
var shot := 0  # on this floor
var rules := {}  # what the host chose, see web/options.js
var bag: Array[Dictionary] = []  # what was found; keycards are in puzzles.gd
var slippers := false  # wears them

var _told: Array[String] = []  # every step of this run, as the server knows them
var _extras: Array[String] = []  # finds and freed people of this run, as the server knows them
var _keyed: Array[String] = []  # steps done with the master key
var _where_t := 0.0  # until the phones hear where the guards are, if they may
var _ending := []  # the title and story shown at the end
var _used_far := false  # a hand took or used something it pointed at
var _since := 0  # when the game started, on this clock, in milliseconds
var _left := INF  # seconds, if there's a time limit
var _time_up := false
var _checker := HTTPRequest.new()  # for a server address someone typed
var _checking := ""
var _hovered: RayButton
var _poke_wait := 0.0
var _status_left := 0.0
var _down_left := 0.0
var _hints_left := 0.0
var _heart_t := 0.0
var _seen_told := 0.0  # don't tell the phones about every glance
var _trouble := ""
var _code := ""  # typed, to try on
var _servers: Array[String] = []  # these, one after another
var _fresh := true  # the next "game" message is the first since connecting
var _refresh := 0.0
var _slow_for := 0.0
var _http := HTTPRequest.new()
var _mission_view := {}  # the "game" message being loaded
var _tries := 0
var _frame := 0
var _near: Grip  # the thing a hand is about to hold


func _ready() -> void:
	Settings.read()
	_start_xr()
	_build_world()
	link.received.connect(_on_message)
	link.refused.connect(_on_refused)
	link.lost.connect(func() -> void: _say("Lost the connection to the phones. Keep going, it’s reconnecting."))
	add_child(link)
	finder.games.connect(func(list: Array) -> void:
		lobby.show_games(list)
		_show_note())
	finder.trouble.connect(func(text: String) -> void:
		_trouble = text
		_show_note())
	finder.knocking.connect(lobby.show_number)
	finder.refused.connect(func(why: String) -> void:
		lobby.show_page("games")
		lobby.note("They said no. Try again in half a minute." if why == "no" else "They couldn’t answer. Try again."))
	finder.let_in.connect(func(base: String, id: String, resume: String) -> void:
		_servers.clear()
		_connect_to(base, id, resume))
	add_child(finder)
	_to_lobby("")


# ------------------------------------------------------------------ headset

func _start_xr() -> void:
	var xr := XRServer.find_interface("OpenXR") as OpenXRInterface
	if xr == null or not xr.is_initialized():
		push_warning("OpenXR is not running; showing a flat preview.")
		return
	get_viewport().use_xr = true
	xr.pose_recentered.connect(lobby.reset)
	xr.session_begun.connect(func() -> void:
		if REFRESH_RATE in xr.get_available_display_refresh_rates():
			xr.display_refresh_rate = REFRESH_RATE
			_refresh = REFRESH_RATE)


## If the headset can't hold 90 frames a second, 72 steady ones look better.
func _watch_speed(delta: float) -> void:
	if _refresh <= 72.0:
		return
	_slow_for = maxf(_slow_for + (delta if delta > 1.35 / _refresh else -delta * 0.5), 0.0)
	if _slow_for > 2.0:
		_refresh = 72.0
		(XRServer.find_interface("OpenXR") as OpenXRInterface).display_refresh_rate = 72.0


func _build_world() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.055, 0.075, 0.105)
	var world := WorldEnvironment.new()
	world.environment = env
	add_child(world)

	add_child(origin)
	camera.position = Vector3(0, 1.6, 0)  # replaced by the headset once tracking starts
	camera.near = 0.03
	camera.far = 50.0
	origin.add_child(camera)
	camera.add_child(veil)
	camera.add_child(hud)
	add_child(sounds)
	add_child(teleporter)

	_build_stage()
	_http.timeout = 90.0  # about 5 MB, maybe over a slow phone connection
	_http.use_threads = true
	_http.request_completed.connect(_on_rooms)
	add_child(_http)
	_checker.timeout = 10.0
	_checker.request_completed.connect(_on_server_checked)
	add_child(_checker)

	lobby.join.connect(func(code: String) -> void:
		_code = code
		_servers = finder.servers()
		if _servers.is_empty():
			lobby.note("No server found yet")
		else:
			_connect_to(_servers.pop_front(), code, ""))
	lobby.knock.connect(finder.knock)
	lobby.gave_up.connect(func() -> void:
		finder.cancel()
		lobby.show_page("games"))
	lobby.server_typed.connect(_check_server)
	lobby.server_dropped.connect(func() -> void:
		_checker.cancel_request()
		Servers.forget()
		_use_server())
	lobby.leaving.connect(func() -> void:
		link.send({"t": "leave"})
		_to_lobby("You left the game."))
	add_child(lobby)

	pad.picked.connect(_pick)
	pad.comfort_chosen.connect(func(on: bool) -> void:
		Settings.comfort = on
		Settings.save())
	pad.leaving.connect(func() -> void:
		pad.close()
		link.send({"t": "leave"})
		_to_lobby("You left the game."))
	add_child(pad)

	for side in ["left", "right"]:
		var hand := Hand.new().setup(side)
		origin.add_child(hand)
		hands.append(hand)

	status.font_size = 48
	status.pixel_size = 0.0009
	status.modulate = Color.WHITE
	status.outline_size = 16
	status.outline_modulate = Color(0.04, 0.05, 0.07)
	status.width = 900
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.no_depth_test = true
	status.render_priority = 50
	status.outline_render_priority = 49
	status.position = Vector3(0, -0.24, -1.0)
	status.rotation_degrees.x = -12
	camera.add_child(status)

	laser = Shapes.block(self, Vector3(0.002, 0.002, 1.0), Shapes.paint(Color(0.55, 0.8, 1.0), 0.0, 1.0))
	laser.visible = false
	for node: Node in [veil, hud, status]:  # not for the security cameras
		for part: Node in [node] + node.find_children("*", "VisualInstance3D", true, false):
			if part is VisualInstance3D:
				part.layers = 2


# ------------------------------------------------------------------ coming and going

func _to_lobby(reason: String) -> void:
	state = State.LOBBY
	link.leave()
	run = 0
	_leave_building()
	lobby.open()
	lobby.note(reason)
	finder.start()
	_show_note()


## A pool of light in the dark, with a few guards standing in it.
func _build_stage() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bright := Color(0.33, 0.36, 0.40)
	var dark := Color(0.055, 0.075, 0.105)
	var n := 40
	for ring: Array in [[0.0, 2.5, bright, bright.lerp(dark, 0.25)], [2.5, 6.0, bright.lerp(dark, 0.25), bright.lerp(dark, 0.75)], [6.0, 11.0, bright.lerp(dark, 0.75), dark]]:
		for i in n:
			var a := Vector3(cos(TAU * i / n), 0, sin(TAU * i / n))
			var b := Vector3(cos(TAU * (i + 1) / n), 0, sin(TAU * (i + 1) / n))
			for p: Array in [[a * ring[0], ring[2]], [a * ring[1], ring[3]], [b * ring[1], ring[3]], [a * ring[0], ring[2]], [b * ring[1], ring[3]], [b * ring[0], ring[2]]]:
				st.set_color(p[1])
				st.add_vertex(p[0])
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	add_child(stage)
	stage.position = LOBBY_AT + Vector3(0, 0, -2)
	Shapes.put(stage, st.commit(), material)
	for at: Vector3 in [Vector3(-1.8, 0, -1.4), Vector3(1.9, 0, -1.1), Vector3(0.1, 0, -3.2)]:
		var g := Guard.new().setup(level, {"name": "ABC"[extras.size()], "path": [[0, 0], [0, -1]], "loop": false, "start": 0, "speed": 1.0, "wait": 1.0})
		stage.add_child(g)
		g.position = at
		g.facing = atan2(at.x, at.z - 2.0)
		g.light(Vector3.ONE * 0.75)
		g._fan.visible = false
		extras.append(g)


func _leave_building() -> void:
	_http.cancel_request()
	while not storeys.is_empty():
		_drop_storey(storeys.pop_back())
	for w in wells:
		w.queue_free()
	wells.clear()
	building = null
	puzzles = null
	things = null
	watch = null
	office = null
	captive = null
	computers = []
	guards = []
	pad.close()
	level = Level.new()
	stage.visible = true
	teleporter.cancel()
	walker.leave_stairs()
	origin.position.y = 0.0
	hud.visible = false
	sounds.hum(false)
	status.visible = false
	Walker.put(origin, camera, LOBBY_AT, 0.0)
	for hand in hands:
		hand.light(Vector3.ONE * 0.8)
	lobby.place(camera.global_transform)
	_hint(0.0)


func _show_note() -> void:
	lobby.show_note(finder.address(), _trouble)


## A typed code may belong to the other server, also when this one is out of date.
func _on_refused(why: String, reason: String) -> void:
	if state == State.CONNECTING and why in ["no-game", "unreachable", "version"] and not _servers.is_empty():
		_connect_to(_servers.pop_front(), _code, "")
	else:
		_to_lobby(reason)


## Keeps a typed address only once a Sneak server has answered there.
func _check_server(text: String) -> void:
	_checker.cancel_request()
	_checking = Servers.clean(text)
	if _checking == "":
		lobby.show_server_note("That isn’t a web address")
		return
	lobby.show_server_note("Checking…")
	if _checker.request(_checking.replace("wss://", "https://") + "/api/hello") != OK:
		lobby.show_server_note("Couldn’t reach that server")


func _on_server_checked(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	var hello: Variant = JSON.parse_string(body.get_string_from_utf8()) if code == 200 else null
	if result != HTTPRequest.RESULT_SUCCESS:
		lobby.show_server_note("Couldn’t reach that server")
	elif code == 429 or code == 503:
		lobby.show_server_note("That server is full for today")
	elif not hello is Dictionary or hello.get("app") != "sneak":
		lobby.show_server_note("That isn’t a Sneak server")
	elif int(hello.get("v", 0)) != ServerLink.PROTOCOL:
		lobby.show_server_note("That server is another version")
	else:
		Servers.save(_checking)
		_use_server()


func _use_server() -> void:
	if state == State.LOBBY:
		finder.start()
		lobby.show_page("games")
		_show_note()


func _connect_to(base: String, game: String, resume: String) -> void:
	finder.stop()
	state = State.CONNECTING
	_fresh = true
	lobby.show_ready("Joining", "One moment.")
	link.enter(base, game, resume)


func _on_message(m: Dictionary) -> void:
	match m.get("t"):
		"joined":
			_fresh = true
			if state == State.CONNECTING:
				state = State.WAITING
				sounds.play("card")
			else:
				_say("Back in touch with the phones")
		"game": _on_game(m.get("game", {}))
		"people":
			if state == State.WAITING and m.get("phones", []).is_empty():
				lobby.show_ready("You’re in", "No phones are here right now. Someone has to open the game on theirs.")


func _on_game(g: Dictionary) -> void:
	if g.get("state") == "playing":
		_since = Time.get_ticks_msec() - int(g.seconds) * 1000
	var fresh := _fresh
	_fresh = false
	match g.get("state"):
		"waiting":
			if state in [State.CONNECTING, State.WAITING]:
				state = State.WAITING
				lobby.show_ready("You’re in", "The people with phones have the plans of the building. Talk to them the whole time, you can’t get out alone.\n\nThe host starts the game on their phone.")
			else:
				_wait_after("The game was stopped", "The host can start a new one.")
		"playing":
			if int(g.run) != run:
				if g.has("mission"):
					_load(g)
			elif fresh and state != State.LOADING:
				_catch_up(g)
		"won", "lost":
			if state in [State.CONNECTING, State.WAITING]:
				state = State.WAITING
				lobby.show_ready("You’re in", "The host can start a new game on their phone.")
			elif int(g.run) == run:
				if state != State.OVER:
					_end(g.state == "won")
				_show_score(g.get("score", {}))
	if state in [State.PLAYING, State.DOWN] and int(g.get("run", 0)) == run:
		_show_hacks(g.get("hacks", []))


## After a dropped connection, tells the server what it missed.
func _catch_up(g: Dictionary) -> void:
	for step in _told:
		if not step in g.done:
			_tell(step)
	for extra in _extras:
		if not extra in g.get("extras", []):
			_tell(extra)
	for i in shot - int(g.shot):
		_tell("shot")
	if _time_up:
		_tell("time")


func _tell(what: String) -> void:
	var news := {"t": "news", "what": what, "run": run}
	if what in _keyed:
		news.by = "key"
	link.send(news)


## Steps carry the number of their floor.
func _tell_step(step: String) -> void:
	_told.append("%d:%s" % [level.number, step])
	_tell(_told[-1])


## Finds and freed people count for the score.
func _tell_extra(id: String) -> void:
	var extra := "%d:%s" % [level.number, id]
	if not extra in _extras:
		_extras.append(extra)
		_tell(extra)


# ------------------------------------------------------------------ a mission

## Fetches the rooms, which are too big for a message.
func _load(g: Dictionary) -> void:
	run = int(g.run)
	rules = g.get("rules", {})
	_left = INF
	_time_up = false
	_mission_view = g
	_tries = 0
	state = State.LOADING
	_leave_building()
	lobby.show_ready("Get ready", "They’re taking you to a building nobody has seen before.")
	_fetch()


func _fetch() -> void:
	_tries += 1
	_http.request(link.rooms_address(), ["x-key: " + link.rooms_key()])


func _on_rooms(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if state != State.LOADING:
		return
	if result == HTTPRequest.RESULT_SUCCESS and code == 200 and await _begin(_mission_view, body):
		return
	if _tries < 4:
		get_tree().create_timer(1.0).timeout.connect(func() -> void:
			if state == State.LOADING:
				_fetch())
	else:
		_to_lobby("Couldn’t load the building. Join the game again.")


## Builds every floor that's still ahead, one per frame. False if the rooms can't be used.
func _begin(g: Dictionary, rooms: PackedByteArray) -> bool:
	var made: Variant = bytes_to_var(rooms) if rooms.size() > 16 else null
	var floors: Array = g.mission.floors
	if not (made is Array and made.size() == floors.size() + 1):
		return false
	var well := Building.to_mesh(made[-1])
	if well == null:
		return false
	while not storeys.is_empty():  # from a try that failed
		_drop_storey(storeys.pop_back())
	_told.assign(g.done)
	_extras.assign(g.get("extras", []))
	_keyed.clear()
	_ending = []
	_fill_bag(floors)
	for i in floors.size():
		var mark := "%d:" % int(floors[i].number)
		if mark + "exit" in g.done:
			continue
		var done: Array = g.done.filter(func(s: String) -> bool: return s.begins_with(mark)).map(func(s: String) -> String: return s.substr(2))
		if not _add_storey(floors[i], made[i], done):
			return false
		await get_tree().process_frame
		if int(g.run) != run or storeys.is_empty():
			return true  # they left meanwhile
	_fill_maps()
	for i in 2:
		wells.append(Stairwell.new().setup(well))
		add_child(wells[i])
	shot = int(g.shot)
	lobby.visible = false
	stage.visible = false
	sounds.hum(true)
	_enter_storey()
	walker.measure(camera)
	_wake()
	_hint(60.0)
	if level.number == int(floors[0].number):
		_say("They locked you in. The power is out. Tell your friends what you see.", 8.0)
	return true


## A floor that waits, unseen and standing still.
func _add_storey(plan: Dictionary, mesh: Array, done: Array) -> bool:
	var s := {"level": Level.new(plan), "building": Building.new(), "puzzles": Puzzles.new(), "guards": [] as Array[Guard], "things": Things.new(), "lights": Lights.new(), "office": Office.new(), "computers": [] as Array[Computer], "captive": null, "watch": Watch.new()}
	storeys.append(s)
	var p: Puzzles = s.puzzles
	for node: Node3D in [s.building, p, s.things, s.lights, s.office]:
		node.visible = false
		add_child(node)
	if not s.building.build(s.level, mesh):
		return false
	p.hands = hands
	p.done.connect(_on_done)
	p.said.connect(_say)
	p.sounded.connect(func(which: String) -> void: sounds.play(which))
	p.siren.connect(_on_siren)
	p.moved_door.connect(func(at: Vector3) -> void: _noise(at, DOOR_NOISE))
	p.heard_door.connect(func(at: Vector3) -> void: sounds.play_at("door", at))
	p.deal(plan, s.level, s.building, done)
	for walk: Dictionary in plan.guards:
		var guard := Guard.new().setup(s.level, walk)
		guard.fired.connect(_on_shot)
		guard.spotted.connect(_on_spotted)
		guard.opens.connect(p.guard_door)
		guard.visible = false
		guard.process_mode = Node.PROCESS_MODE_DISABLED
		guard.keen = KEEN.get(rules.get("alert"), 1.0)
		guard.shows_view = rules.get("light", true)
		guard.roams = rules.get("roam", false)
		s.guards.append(guard)
		add_child(guard)
		guard.light(s.building.light_at(guard.position))
	_add_extras(s, plan, done)
	return true


## What else there is on a floor: things to move, light switches, computers, a captive.
func _add_extras(s: Dictionary, plan: Dictionary, done: Array) -> void:
	var mark := "%d:" % s.level.number
	var known := _extras.filter(func(x: String) -> bool: return x.begins_with(mark)).map(func(x: String) -> String: return x.substr(2))
	var t: Things = s.things
	t.setup(s.level, s.building, hands, s.guards)
	t.hide_finds(plan.get("finds", []), known)
	t.keep = func(thing: Thing) -> bool: return pad.covers(thing.place) and not pad.is_full()
	t.heard.connect(_on_heard)
	t.found.connect(_on_found)
	t.bagged.connect(_on_bagged)
	t.lost.connect(func(thing: Thing) -> void:
		if thing.find.has("id"):
			_on_bagged(thing)
		else:
			t.remove(thing))
	t.hit.connect(func(_by: Thing, whom: Guard, from: Vector3) -> void:
		if whom.mode != Guard.Mode.AIM:
			whom.send_to(Vector3(from.x, 0, from.z)))
	var lights: Lights = s.lights
	lights.setup(s.level, s.building)
	lights.switched.connect(func(_zone: int, at: Vector3, _on: bool, by_player: bool) -> void:
		sounds.play_at("switch", at, -8.0)
		t.relight()
		s.puzzles.relight()
		if by_player:
			_noise(at, 1.0))
	s.office.setup(s.level, s.building)
	s.watch.setup(s.level, lights, s.guards)
	s.watch.fixed.connect(func(id: String) -> void:
		s.office.stop(id)
		_tell("fixed:%d:%s" % [s.level.number, id]))
	var carry: Variant = plan.get("carry")
	if carry is Dictionary and int(carry.guard) < s.guards.size() and not "card-" + String(carry.color) in done:
		var guard: Guard = s.guards[int(carry.guard)]
		guard.carry(carry.color).on_take = func(hand: Hand) -> void:
			guard.drop_card()
			s.puzzles.give_card(carry.color, hand)
	if plan.get("captive") is Dictionary and not "captive" in known:
		var c := Captive.new().setup(s.level, plan.captive)
		c.visible = false
		c.process_mode = Node.PROCESS_MODE_DISABLED
		add_child(c)
		c.light(s.building.light_at(c.position))
		c.opens.connect(s.puzzles.guard_door)
		c.freed.connect(func() -> void:
			_tell_extra("captive")
			_say("You freed someone. They’ll sneak out on their own.", 5.0))
		s.captive = c
	for about: Dictionary in plan.get("computers", []):
		var c := Computer.new().setup(s.level, s.building, about)
		c.visible = false
		c.sounded.connect(func(which: String, at: Vector3) -> void: sounds.play_at(which, at, -10.0))
		add_child(c)
		c.light()
		s.computers.append(c)


func _drop_storey(s: Dictionary) -> void:
	s.puzzles.clear()
	for node: Variant in s.guards + s.computers + [s.puzzles, s.things, s.lights, s.office, s.captive, s.building]:
		if is_instance_valid(node):
			node.queue_free()


## Shows the first floor in the list. There's never more than one to draw.
func _enter_storey() -> void:
	var s := storeys[0]
	level = s.level
	building = s.building
	puzzles = s.puzzles
	guards = s.guards
	things = s.things
	watch = s.watch
	office = s.office
	captive = s.captive
	computers = s.computers
	for node: Node3D in [building, puzzles, things, s.lights, office] + computers:
		node.visible = true
	office.play(true)
	for g: Node3D in guards + ([captive] if captive else []):
		g.visible = true
		g.process_mode = Node.PROCESS_MODE_INHERIT
	for i in wells.size():
		wells[i].visible = i < level.stairs.size()
		if wells[i].visible:
			wells[i].place(level.stairs[i], level.number)


## Halfway down the stairs, behind a shut door, this floor makes way for the next. The
## stairs look the same from both, so nobody can tell.
func _go_down() -> void:
	var from := walker.stairs
	_tell_step("exit")
	var old: Dictionary = storeys.pop_front()
	_enter_storey()
	_drop_storey(old)
	var to := level.stairs_at("entry")
	var head := camera.global_position
	var at := to.world(from.local(Vector2(head.x, head.z)))
	var by := Vector3(at.x - head.x, Stairs.RISE, at.y - head.z)
	origin.global_position += by
	for hand in hands:
		hand.jump(by)
	teleporter.cancel()
	walker.stairs = to
	walker.ground += Stairs.RISE
	shot = 0
	for g in guards:
		g.reset()
	var patrol := "Nobody is" if guards.is_empty() else "One guard is" if guards.size() == 1 else "%s guards are" % NUMBERS[guards.size()]
	var chances := _chances()
	_say("Floor %d. %s on patrol.%s" % [level.number, patrol, "" if chances == 0 else " You have one new chance." if chances == 1 else " You have %s new chances." % NUMBERS[chances].to_lower()], 7.0)


## On each floor; 0 is no end of them.
func _chances() -> int:
	return int(rules.get("chances", 3))


func _elapsed() -> float:
	return (Time.get_ticks_msec() - _since) / 1000.0


## Time runs on the real clock, as it does on the phones.
func _watch_time() -> void:
	var limit := float(rules.get("limit", 0)) * 60.0
	if limit <= 0.0:
		return
	var left := limit - _elapsed()
	if left <= 0.0:
		_time_up = true
		_tell("time")
		_end(false)
		return
	for mark: Array in [[300.0, "Five minutes left"], [60.0, "One minute left"]]:
		if left <= mark[0] and _left > mark[0] and _left < INF:
			_say(mark[1], 5.0)
	_left = left


## Where this floor starts, at first and after being shot: the locked room, or the stairs.
func _wake() -> void:
	state = State.PLAYING
	hud.visible = true
	var spawn: Dictionary = level.data.spawn
	Walker.put(origin, camera, Level.to_place(spawn.at), deg_to_rad(spawn.turn))
	walker.leave_stairs()
	walker.stairs = level.stairs_at("entry")
	puzzles.shut("entry")
	watch.reset()
	for g in guards:
		g.reset()


func _on_done(step: String) -> void:
	_tell_step(step)
	match step:
		"power": _say("The keypad has power. Find four signs, and ask your friends what they mean.", 7.0)
		"door":
			_say("The door is unlocked. Take the handle. %s for boots." % ("Watch the red light on the floor, and listen" if rules.get("light", true) else "Listen"), 7.0)
			_hint(20.0)
		"alarm": _say("The exit alarm is off")
		"exit": pass
		_:
			if step.begins_with("card-"):
				_say("You have the %s card. It hangs on your left sleeve." % step.trim_prefix("card-"), 6.0)
			else:
				_say("Room %s is unlocked" % level.door(step).rooms[0])


func _on_spotted() -> void:
	for hand in hands:
		hand.pulse(1.0, 0.3)
	if _seen_told <= 0.0:
		_seen_told = 5.0
		_tell("seen")


func _on_siren(at: Vector3) -> void:
	sounds.play("siren")
	_tell("siren")
	for g in guards:
		g.send_to(at)


func _on_shot() -> void:
	if state != State.PLAYING:
		return
	shot += 1
	_tell("shot")
	state = State.DOWN
	teleporter.cancel()
	pad.close()
	_down_left = DOWN_SECONDS
	veil.shot()
	sounds.play("shatter")
	for hand in hands:
		hand.pulse(1.0, 0.5)


func _get_up() -> void:
	var left := _chances() - shot
	if _chances() > 0 and left <= 0:
		_end(false)
		return
	_wake()
	_say("They dragged you back to where this floor starts.%s" % ("" if left < 1 else " This is your last chance." if left == 1 else " %s chances left." % NUMBERS[left]), 6.0)


func _end(won: bool) -> void:
	state = State.OVER
	sounds.play("win" if won else "lose")
	var seconds := int(_elapsed())
	var time := "%d:%02d" % [seconds / 60, seconds % 60]
	_ending = ["You got out!" if won else "Time’s up" if _time_up else "They got you", ("It took you %s. " % time if won else "") + "The host can start a new game on their phone. It will be a different building."]
	_wait_after(_ending[0], _ending[1])


## The server counts the points, so they come a moment later.
func _show_score(score: Dictionary) -> void:
	if score.is_empty() or _ending.is_empty() or state != State.OVER:
		return
	var lines := PackedStringArray()
	for l: Array in score.lines:
		if int(l[2]) != 0:
			var count: String = l[1] if l[1] is String else str(int(l[1]))
			lines.append("%s%s: %+d" % [l[0], " (%s)" % count if count != "" else "", int(l[2])])
	lobby.show_ready("%s  %d points" % [_ending[0], int(score.total)], "%s\n\nRank: %s. The host can start a new game." % ["\n".join(lines), score.rank])


func _wait_after(title: String, story: String) -> void:
	state = State.OVER
	_leave_building()
	lobby.show_ready(title, story)


# ------------------------------------------------------------------ words and pointing

func _say(text: String, seconds := 4.5) -> void:
	if state in [State.LOBBY, State.WAITING, State.OVER]:
		return
	status.text = text
	status.visible = text != ""
	_status_left = seconds


func _hint(seconds: float) -> void:
	_hints_left = seconds
	hands[0].hint("Stick: walk\nCrouch down: silent\nTrigger: pinch\nGrip: hold, or in the air for your bag" if seconds > 0.0 else "")
	hands[1].hint("Stick forward: jump\nStick sideways: turn\nLift your finger off the trigger to point\nTrigger: pinch, or use what you point at\nGrip: hold, or in the air for your bag" if seconds > 0.0 else "")


func _press(hand: Hand, button: RayButton) -> void:
	hand.pulse(0.5, 0.02)
	if button.reach == INF:
		sounds.play("tap")
	_poke_wait = 0.12
	button.sink()
	button.pressed.emit(button.value)


## Fingers first: what this hand holds, presses with its index finger, or could take
## hold of. True if it's busy with something close by, and shouldn't point.
func _touch(hand: Hand, delta: float) -> bool:
	if hand.holding:
		if hand.pinching or hand.gripping:
			hand.holding.hold(hand, delta)
		else:
			hand.holding.drop()
			_poke_wait = 0.35  # the fingers that open don't press what's in front of them
		return true
	if _poke_wait <= 0.0:
		for b in RayButton.close:
			if b.poke(hand.last_tip, hand.tip):
				_press(hand, b)
				return true
	var best: Grip = null
	var close := 0.11
	for g in Grip.close:
		if g.usable() and g.held_by == null:
			# Thumb and index for the trigger, the whole hand for the grip.
			var d := minf(g.away(hand.pinch_at), g.away(hand.palm))
			if d < close:
				close = d
				best = g
	if best and close < (0.055 if not best is Things.Carrier else 0.085):
		if _near != best:
			_glow(best)
			hand.pulse(0.15, 0.01)
		if hand.just_pinched or hand.just_gripped:
			_glow(null)
			hand.pulse(0.5, 0.03)
			best.take(hand)
		return true
	if best:
		return true
	for b in RayButton.close:
		if b.touch and not b.quiet and b.reach != INF and b.is_visible_in_tree() and b.away(hand.tip) < 0.12:
			return true
	return false


func _glow(on: Grip) -> void:
	if is_instance_valid(_near) and _near.glow.is_valid():
		_near.glow.call(false)
	_near = on
	if on and on.glow.is_valid():
		on.glow.call(true)


## Or points at things from further away. Returns the button it points at, if any.
func _point(hand: Hand) -> RayButton:
	var pose := hand.aim.global_transform
	var best: RayButton = null
	var thing: Grip = null
	var near := INF
	for b in RayButton.close:
		var t := b.hit(pose.origin, -pose.basis.z)
		if t > 0.0 and t < near:
			near = t
			best = b
	for g in Grip.close:
		if g.on_far.is_valid() and g.usable() and g.held_by == null and g.global_position.distance_to(pose.origin) < Puzzles.REACH and not hand.wrist.is_ancestor_of(g):
			var t := g.hit(pose.origin, -pose.basis.z)
			if t > 0.0 and t < near + 0.06 and level.sees(pose.origin, pose.origin - pose.basis.z * maxf(t - 0.12, 0.0)):
				near = t
				thing = g
				best = null
	if thing == null and (best == null or best.quiet):
		return null
	var start := hand.tip
	var end := pose.origin - pose.basis.z * near
	if start.distance_to(end) > 0.02:
		laser.visible = true
		laser.global_transform = Transform3D(Basis.looking_at(end - start) * Basis.from_scale(Vector3(1, 1, start.distance_to(end))), (start + end) / 2.0)
	if thing:
		if _near != thing:
			_glow(thing)
		# Things lying about need the trigger: grip in the air opens the bag.
		if hand.just_pinched or hand.just_gripped and not thing is Things.Carrier:
			_glow(null)
			_used_far = true
			hand.pulse(0.5, 0.03)
			thing.on_far.call(hand)
	elif hand.just_pulled and _poke_wait <= 0.0:
		_press(hand, best)
	return best


func _use_hands(delta: float) -> void:
	_frame += 1
	if _frame % 5 == 0:
		RayButton.gather(camera.global_position)
		Grip.gather(camera.global_position)
	laser.visible = false
	var before := _near
	var target: RayButton = null
	var busy := false
	for hand in hands:
		if pad.hand == hand:
			if hand.tracked and hand.gripping:
				hand.show_hint(false)
				busy = true
				continue
			pad.close()
		if not hand.tracked:
			continue
		_used_far = false
		var close := _touch(hand, delta)
		hand.show_hint(not close)
		if close:
			busy = true
		elif target == null:
			target = _point(hand)
			if target and target != _hovered:
				hand.pulse(0.15, 0.01)
				sounds.play("hover")
		if hand.just_gripped and not close and not _used_far and hand.holding == null:
			_open_pad(hand)
	if _near and _near == before and not laser.visible and not busy:
		_glow(null)
	if target != _hovered:
		if is_instance_valid(_hovered):
			_hovered.hover(false)
		_hovered = target
	if target:
		target.hover(true)


# ------------------------------------------------------------------ the Grab menu and the bag

func _open_pad(hand: Hand) -> void:
	if state != State.PLAYING or pad.visible or _is_poking(hand):
		return
	pad.show_floor("Floor %d" % level.number)
	pad.show_bag(_inventory(), slippers)
	pad.open(hand, camera.global_transform)
	status.visible = false  # it'd be in front
	hand.pulse(0.3, 0.02)
	sounds.play("tap")


## A fist with a lifted finger, close to something to press, isn't asking for the bag.
func _is_poking(hand: Hand) -> bool:
	if hand.on_trigger:
		return false
	var ahead := -hand.aim.global_basis.z
	return RayButton.close.any(func(b: RayButton) -> bool: return not b.quiet and b.reach != INF and b.is_visible_in_tree() and b.away(hand.tip) < 0.4 and ahead.angle_to(b.global_position - hand.tip) < 1.0)


## Keycards first, then what was found.
func _inventory() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for color in puzzles.cards():
		out.append({"k": "card", "color": color})
	out.append_array(bag)
	return out


## Something was chosen: the hand that holds the menu open gets it.
func _pick(item: Dictionary) -> void:
	var hand := pad.hand
	if hand == null or state != State.PLAYING:
		return
	if item.k == "slippers":
		slippers = not slippers
		pad.show_bag(_inventory(), slippers)
		_say("Soft slippers. Your steps are half as loud." if slippers else "You took the slippers off.")
		return
	pad.close()
	if item.k == "card":
		puzzles.give_card(item.color, hand)
	else:
		bag.erase(item)
		things.give(item, hand)


func _on_bagged(t: Thing) -> void:
	var item := t.find if t.find.has("k") else {"k": t.k}
	if not item in bag:
		bag.append(item)
	things.remove(t)
	sounds.play("hover")
	if pad.visible:
		pad.show_bag(_inventory(), slippers)


## Hidden things are the player's for good once they've been in a hand.
func _on_found(t: Thing) -> void:
	sounds.play("card")
	_tell_extra(t.find.id)
	t.find.level = level
	match t.k:
		"note": _say("A code! Let go, and it goes into your bag. Hold grip in the air to open that.", 6.0)
		"map": _say("A map. The crosses are things to find. It goes into your bag.", 6.0)
		"key": _say("The master key. Hold it to a locked door, and it opens. It works once.", 7.0)
		"slippers": _say("Soft slippers. Put them on from your bag: hold grip in the air.", 6.0)
		_: _say("%s! One for the collection." % Models.title(t.find))


## What was found before, for a headset that comes back into the game.
func _fill_bag(floors: Array) -> void:
	bag.clear()
	slippers = false
	for f: Dictionary in floors:
		for item: Dictionary in f.get("finds", []):
			var id := "%d:%s" % [int(f.number), item.id]
			if id in _extras and not id + ".used" in _extras:
				var had := item.duplicate()
				had.known = true
				had.floor = int(f.number)
				if item.k == "map":
					had.level = Level.new(f)
				bag.append(had)


func _fill_maps() -> void:
	for item in bag:
		for s in storeys:
			if item.get("floor", -1) == s.level.number:
				item.level = s.level


## The master key opens what it's held to.
func _use_key() -> void:
	for hand in hands:
		var t := things.held(hand)
		if t == null or t.k != "key":
			continue
		var gate := puzzles.gate_at(t.place)
		if gate.is_empty():
			continue
		_keyed.append("%d:%s" % [level.number, gate.step])
		hand.pulse(0.9, 0.08)
		things.remove(t)
		puzzles.open_by_key(gate.door, gate.step)


# ------------------------------------------------------------------ what the phones do

## Telephones that ring and doors that beep because a phone made them.
func _show_hacks(list: Array) -> void:
	for hack: String in list:
		var id := hack.substr(2)
		if watch == null or hack == "" or int(hack.left(1)) != level.number:
			_tell("fixed:" + hack)  # nobody there to hear it
		elif not watch.ringing.has(id):
			var spot := office.spot(id)
			if spot.is_empty():
				_tell("fixed:" + hack)
				continue
			office.ring(id, spot)
			watch.ring(id, spot.at, spot.stand)


func _tell_where(delta: float) -> void:
	_where_t -= delta
	if _where_t > 0.0 or not rules.get("live", false):
		return
	_where_t = 1.5
	link.send({"t": "where", "run": run, "floor": level.number, "at": guards.map(func(g: Guard) -> Array: return [snappedf(g.position.x, 0.01), snappedf(g.position.z, 0.01), snappedf(wrapf(g.facing, -PI, PI), 0.01)])})


# ------------------------------------------------------------------ every frame

## Something was moved, dropped or thrown.
func _on_heard(at: Vector3, radius: float, which: String, volume: float) -> void:
	sounds.play_at(which, at, volume, randf_range(0.93, 1.07))
	if radius > 0.0:
		_noise(at, radius)


func _process(delta: float) -> void:
	_watch_speed(delta)
	_poke_wait -= delta
	_seen_told -= delta
	for hand in hands:
		hand.update(delta)
	if stage.visible:
		for g in extras:
			g._animate(delta)
	if state == State.PLAYING:
		_play(delta)
	elif state == State.DOWN:
		_down_left -= delta
		if _down_left <= 0.0:
			_get_up()
	if state in [State.PLAYING, State.DOWN]:
		_watch_time()
	veil.update(delta, walker.speed if state == State.PLAYING else 0.0, _danger() if state == State.PLAYING else 0.0, state == State.DOWN)
	if state != State.DOWN:
		if state == State.PLAYING:
			things.aim()
		_use_hands(delta)
	if lobby.visible:
		lobby.follow(camera.global_transform, delta, _hovered != null)
	if _status_left > 0.0:
		_status_left -= delta
		if _status_left <= 0.0:
			status.visible = false
	if _hints_left > 0.0:
		_hints_left -= delta
		if _hints_left <= 0.0:
			_hint(0.0)


## Something the player does that can be heard `radius` metres away. The stairs are out of
## earshot.
func _noise(at: Vector3, radius: float) -> void:
	if state != State.PLAYING:
		return
	var most := radius / 14.0  # with nobody near
	if absf(walker.ground) < 1.0:
		for g in guards:
			most = maxf(most, g.earshot(at, radius))
			g.hear(at, radius)
	hud.hear(radius, most)


## How close the player is to being shot, 0 to 1.
func _danger() -> float:
	var most := 0.0
	for g in guards:
		most = maxf(most, g.awareness if g.last_seen != Vector3.INF else 0.0)
	return most


func _play(delta: float) -> void:
	var before := origin.global_position
	var jumped := teleporter.update(hands[1], camera.global_position, level, walker)
	var turn := Vector2.ZERO if teleporter.aiming else hands[1].stick
	walker.update(delta, origin, camera, Vector2.ZERO if Settings.comfort else hands[0].stick, turn, level)
	if jumped:
		origin.global_position += Vector3(teleporter.target.x - camera.global_position.x, 0, teleporter.target.y - camera.global_position.z)
		walker.stairs = teleporter.landing.stairs
		origin.global_position.y += teleporter.landing.ground - walker.ground
		walker.ground = teleporter.landing.ground
		walker.stepped = true
		walker.noise = 0.0 if walker.low else 3.0
		hands[1].pulse()
	if slippers:
		walker.noise *= 0.5
	for hand in hands:
		hand.jump(origin.global_position - before)
	if walker.stairs and walker.stairs.door == "exit" and walker.ground < -0.4:
		puzzles.shut("exit")
		if walker.ground < -1.0:
			_go_down()
	var head := camera.global_position
	var here := absf(walker.ground) < 1.0  # not on the stairs, where no guard looks
	if walker.stepped:
		sounds.play("step", randf_range(0.9, 1.1))
	if walker.noise > 0.0:
		_noise(Vector3(head.x, 0, head.z), walker.noise)
	hud.update(delta, walker.low)
	things.quiet = 0.5 if walker.low else 1.0
	things.update(delta, head)
	_use_key()
	storeys[0].lights.update(delta, head)
	office.update(delta, head)
	for c in computers:
		c.update(delta, head)
	watch.update(delta)
	var gloom := 0.55 if building.is_dark(building.zone_at(Vector2(head.x, head.z))) else 1.0
	for g in guards:
		g.gloom = gloom
		g.update(delta, head, walker.low, here)
		g.light(building.light_at(g.position), delta)
	for hand in hands:
		hand.light(building.light_at(hand.palm))
	if captive:
		captive.light(building.light_at(captive.position), delta)
		if not captive.update(delta, head):
			captive.queue_free()
			captive = null
			storeys[0].captive = null
	puzzles.update(delta, head)
	_tell_where(delta)
	if pad.visible:
		var seconds := int(_left if _left < INF else _elapsed())
		pad.show_clock("%d:%02d%s" % [seconds / 60, seconds % 60, " left" if _left < INF else ""])
	var danger := _danger()
	_heart_t -= delta
	if danger > 0.12 and _heart_t <= 0.0:
		_heart_t = lerpf(0.95, 0.38, danger)
		sounds.play("heart")
		for hand in hands:
			hand.pulse(danger * 0.6, 0.04)
	if level.stairs_at("exit") == null and walker.stairs == null and (head.z > level.size.y + 0.5 or head.z < -0.5) and "open" in puzzles.steps:
		_tell_step("exit")
		_end(true)
