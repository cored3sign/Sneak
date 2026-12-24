extends Node3D
## Sneak for Quest.
##
## Flow: the menu (find a game, be let in) -> wait for the host to start -> play, until
## out or shot three times -> wait for the host to start again.
## The headset runs the building and the guards. The server deals the mission, keeps the
## score and tells the phones what has been done, never where anyone is.

const REFRESH_RATE := 90.0
const DOWN_SECONDS := 2.6  # on the floor after being shot
const CHANCES := 3  # see server/game.js

enum State { LOBBY, CONNECTING, WAITING, PLAYING, DOWN, OVER }

var state := State.LOBBY
var level := Level.new()
var origin := XROrigin3D.new()
var camera := XRCamera3D.new()
var building := Building.new()
var puzzles := Puzzles.new()
var guards: Array[Guard] = []
var hands: Array[Hand] = []
var walker := Walker.new()
var teleporter := Teleporter.new()
var veil := Veil.new()
var sounds := Sounds.new()
var link := ServerLink.new()
var finder := GameFinder.new()
var lobby := HeadsetLobby.new()
var status := Label3D.new()
var laser: MeshInstance3D

var run := 0
var shot := 0

var _seconds := 0.0  # played, for the end
var _hovered: RayButton
var _poke_wait := 0.0
var _status_left := 0.0
var _down_left := 0.0
var _hints_left := 0.0
var _heart_t := 0.0
var _seen_told := 0.0  # don't tell the phones about every glance
var _trouble := ""
var _fresh := true  # the next "game" message is the first since connecting
var _refresh := 0.0
var _slow_for := 0.0


func _ready() -> void:
	_start_xr()
	_build_world()
	link.received.connect(_on_message)
	link.refused.connect(func(_why: String, reason: String) -> void: _to_lobby(reason))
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
	finder.let_in.connect(func(base: String, id: String, resume: String) -> void: _connect_to(base, id, resume))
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
	env.background_color = Color.WHITE
	var world := WorldEnvironment.new()
	world.environment = env
	add_child(world)

	add_child(origin)
	camera.position = Vector3(0, 1.6, 0)  # replaced by the headset once tracking starts
	camera.near = 0.03
	camera.far = 50.0
	origin.add_child(camera)
	camera.add_child(veil)
	add_child(sounds)
	add_child(teleporter)

	building.build(level)
	add_child(building)
	add_child(puzzles)
	puzzles.setup(level)
	puzzles.done.connect(_on_done)
	puzzles.said.connect(_say)
	puzzles.sounded.connect(func(which: String) -> void: sounds.play(which))
	puzzles.siren.connect(_on_siren)
	for plan: Dictionary in level.data.guards:
		var g := Guard.new().setup(level, plan)
		g.fired.connect(_on_shot)
		g.spotted.connect(_on_spotted)
		guards.append(g)
		add_child(g)

	lobby.join.connect(func(code: String) -> void:
		if finder.base == "":
			lobby.note("No server found yet")
		else:
			_connect_to(finder.base, code, ""))
	lobby.knock.connect(finder.knock)
	lobby.gave_up.connect(func() -> void:
		finder.cancel()
		lobby.show_page("games"))
	lobby.leaving.connect(func() -> void:
		link.send({"t": "leave"})
		_to_lobby("You left the game."))
	add_child(lobby)

	for side in ["left", "right"]:
		var hand := Hand.new().setup(side)
		hand.crouch_pressed.connect(func() -> void:
			if state == State.PLAYING:
				walker.crouching = not walker.crouching)
		origin.add_child(hand)
		hands.append(hand)

	status.font_size = 48
	status.pixel_size = 0.0007
	status.modulate = Color(0.04, 0.04, 0.04)
	status.outline_size = 16
	status.outline_modulate = Color.WHITE
	status.width = 900
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.no_depth_test = true
	status.render_priority = 50
	status.outline_render_priority = 49
	status.position = Vector3(0, -0.24, -1.0)
	status.rotation_degrees.x = -12
	camera.add_child(status)

	laser = Puzzles._solid(self, Vector3(0.002, 0.002, 1.0), Color(0.1, 0.1, 0.1))
	laser.visible = false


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


## An empty white place with the guards standing around.
func _leave_building() -> void:
	building.visible = false
	puzzles.visible = false
	teleporter.cancel()
	walker.crouching = false
	walker.update(9.0, origin, camera, Vector2.ZERO, Vector2.ZERO, level)  # stand up
	sounds.hum(false)
	status.visible = false
	Walker.put(origin, camera, Vector3(14, 0, 40), 0.0)
	var poses := [Vector3(12.2, 0, 36.6), Vector3(15.9, 0, 36.9), Vector3(14.1, 0, 34.8)]
	for i in guards.size():
		var g := guards[i]
		g.reset()
		g.position = poses[i]
		g.facing = atan2(-(14.0 - poses[i].x), -(40.0 - poses[i].z))
		g._fan.visible = false
		g._animate(1.0)
	lobby.place(camera.global_transform)
	_hint(0.0)


func _show_note() -> void:
	lobby.show_note(finder.base.trim_prefix("ws://"), _trouble)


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
				_begin(g)
			elif fresh:
				_catch_up(g)
		"won", "lost":
			if state in [State.CONNECTING, State.WAITING]:
				state = State.WAITING
				lobby.show_ready("You’re in", "The host can start a new game on their phone.")
			elif int(g.run) == run and state != State.OVER:
				_end(g.state == "won")


## After a dropped connection, tells the server what it missed.
func _catch_up(g: Dictionary) -> void:
	for step in puzzles.steps:
		if step != "opened" and not step in g.done:
			_tell(step)
	for i in shot - int(g.shot):
		_tell("shot")


func _tell(what: String) -> void:
	link.send({"t": "news", "what": what, "run": run})


# ------------------------------------------------------------------ a mission

func _begin(g: Dictionary) -> void:
	run = int(g.run)
	shot = int(g.shot)
	_seconds = float(g.seconds)
	puzzles.deal(g.mission, g.done)
	lobby.visible = false
	building.visible = true
	puzzles.visible = true
	sounds.hum(true)
	_wake()
	_hint(60.0)
	_say("They locked you in. The power is out. Tell your friends what you see.", 8.0)


## In the storage room, at the start and after being shot.
func _wake() -> void:
	state = State.PLAYING
	walker.crouching = false
	var spawn: Dictionary = level.data.spots.spawn
	Walker.put(origin, camera, Level.to_place(spawn.at), deg_to_rad(spawn.turn))
	for g in guards:
		g.reset()


func _on_done(step: String) -> void:
	_tell(step)
	match step:
		"power": _say("The keypad has power. Find four signs, and ask your friends what they mean.", 7.0)
		"door":
			_say("The door is open. Watch the red light on the floor, and listen for boots.", 7.0)
			_hint(20.0)
		"card": _say("You have the keycard")
		"alarm": _say("The exit alarm is off")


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
	_down_left = DOWN_SECONDS
	veil.shot()
	sounds.play("shatter")
	for hand in hands:
		hand.pulse(1.0, 0.5)


func _get_up() -> void:
	if shot >= CHANCES:
		_end(false)
		return
	_wake()
	var left := CHANCES - shot
	_say("They dragged you back. %s" % ("Two chances left." if left == 2 else "This is your last chance."), 6.0)


func _end(won: bool) -> void:
	state = State.OVER
	sounds.play("win" if won else "lose")
	var time := "%d:%02d" % [int(_seconds) / 60, int(_seconds) % 60]
	_wait_after("You got out!" if won else "They got you", ("It took you %s. " % time if won else "") + "The host can start a new game on their phone. Everything will be in a different place.")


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
	hands[0].hint("Stick: walk\nX: crouch" if seconds > 0.0 else "")
	hands[1].hint("Stick forward: jump\nStick sideways: turn\nA: crouch\nTrigger: use what you point at" if seconds > 0.0 else "")


func _press(hand: Hand, button: RayButton) -> void:
	hand.pulse(0.5, 0.02)
	if button.reach == INF:
		sounds.play("tap")
	_poke_wait = 0.25
	button.pressed.emit(button.value)


## Lets a hand touch buttons, or point at them. Returns the one it points at, if any.
func _point(hand: Hand) -> RayButton:
	if _poke_wait <= 0.0:
		for b in RayButton.all:
			if b.poke(hand.last_tip, hand.tip):
				_press(hand, b)
				return null
	var pose := hand.aim.global_transform
	var best: RayButton = null
	var near := INF
	for b in RayButton.all:
		var t := b.hit(pose.origin, -pose.basis.z)
		if t > 0.0 and t < near:
			near = t
			best = b
	if best == null or best.quiet:
		return null
	var start := pose * Hand.TIP
	var end := pose.origin - pose.basis.z * near
	if start.distance_to(end) > 0.01:
		laser.visible = true
		laser.global_transform = Transform3D(Basis.looking_at(end - start) * Basis.from_scale(Vector3(1, 1, start.distance_to(end))), (start + end) / 2.0)
	if hand.just_pulled and _poke_wait <= 0.0:
		_press(hand, best)
	return best


func _use_hands() -> void:
	laser.visible = false
	var target: RayButton = null
	for hand in hands:
		if hand.tracked and target == null:
			target = _point(hand)
			if target and target != _hovered:
				hand.pulse(0.15, 0.01)
				sounds.play("hover")
	if target != _hovered:
		if is_instance_valid(_hovered):
			_hovered.hover(false)
		_hovered = target
	if target:
		target.hover(true)


# ------------------------------------------------------------------ every frame

func _process(delta: float) -> void:
	_watch_speed(delta)
	_poke_wait -= delta
	_seen_told -= delta
	for hand in hands:
		hand.update(delta)
	if state == State.PLAYING:
		_seconds += delta
		_play(delta)
	elif state == State.DOWN:
		_seconds += delta
		_down_left -= delta
		if _down_left <= 0.0:
			_get_up()
	veil.update(delta, walker.speed if state == State.PLAYING else 0.0, _danger() if state == State.PLAYING else 0.0, state == State.DOWN)
	if state != State.DOWN:
		_use_hands()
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


## How close the player is to being shot, 0 to 1.
func _danger() -> float:
	var most := 0.0
	for g in guards:
		most = maxf(most, g.awareness if g.last_seen != Vector3.INF else 0.0)
	return most


func _play(delta: float) -> void:
	var before := origin.global_position
	var jumped := teleporter.update(hands[1], camera.global_position, level)
	var turn := Vector2.ZERO if teleporter.aiming else hands[1].stick
	walker.update(delta, origin, camera, hands[0].stick, turn, level)
	if jumped:
		origin.global_position += Vector3(teleporter.target.x - camera.global_position.x, 0, teleporter.target.y - camera.global_position.z)
		walker.stepped = true
		walker.noise = 0.0 if walker.is_low(camera) else 3.0
		hands[1].pulse()
	for hand in hands:
		hand.jump(origin.global_position - before)
	var head := camera.global_position
	if walker.stepped:
		sounds.play("step", randf_range(0.9, 1.1))
	for g in guards:
		if walker.noise > 0.0:
			g.hear(Vector3(head.x, 0, head.z), walker.noise)
		g.update(delta, head, walker.is_low(camera), true)
	var danger := _danger()
	_heart_t -= delta
	if danger > 0.12 and _heart_t <= 0.0:
		_heart_t = lerpf(0.95, 0.38, danger)
		sounds.play("heart")
		for hand in hands:
			hand.pulse(danger * 0.6, 0.04)
	if head.z > level.size.y + 0.5 and "opened" in puzzles.steps:
		_tell("exit")
		_end(true)
