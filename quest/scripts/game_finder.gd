class_name GameFinder
extends Node
## Looks for games in two places at once: a server on the same Wi-Fi, and the one on the
## internet. Each has its own connection, so either can be missing.

signal games(list: Array)  # [{ id, name }], the ones on this Wi-Fi first
signal knocking(number: int)
signal refused(why: String)  # "no" from the host, or "gone" if they can't answer
signal let_in(base: String, id: String, resume: String)
signal trouble(text: String)  # "" once it's over

const HTTP_PORT := 8797
const DISCOVERY_PORT := 8798
const OFFLINE_AFTER := 6.0
const CHECK_AGAIN := 30.0  # seconds, when a server has explained why it can't help


## One of the two places.
class Place:
	var link := ServerLink.new()
	var base := ""  # the server's address, once known
	var answered := false
	var games := []
	var problem := ""
	var again := -1.0  # seconds before asking once more


var running := false

var _home := Place.new()
var _net := Place.new()
var _knocked: Place
var _udp := PacketPeerUDP.new()
var _probe := HTTPRequest.new()
var _searching := false
var _search_t := 0.0
var _searched_for := 0.0
var _silent := 0.0
var _trouble := ""


func _ready() -> void:
	for place: Place in [_home, _net]:
		add_child(place.link)
		place.link.received.connect(_on_message.bind(place))
		place.link.lost.connect(_on_lost.bind(place))
		place.link.refused.connect(_on_refused.bind(place))
		place.link.admitted.connect(func(id: String, resume: String) -> void: let_in.emit(place.base, id, resume))
	_probe.timeout = 1.5
	_probe.request_completed.connect(func(result: int, code: int, _h: PackedStringArray, body: PackedByteArray) -> void:
		if _searching and result == HTTPRequest.RESULT_SUCCESS and code == 200 and "sneak" in body.get_string_from_utf8():
			_found("ws://127.0.0.1:%d" % HTTP_PORT))
	add_child(_probe)


func start() -> void:
	stop()
	running = true
	_silent = 0.0
	_home.base = ""
	_net.base = ""
	# Tests bring their own servers, so they never meet a real one.
	var home := OS.get_environment("SNEAK_HOME") if OS.is_debug_build() else ""
	var relay := OS.get_environment("SNEAK_RELAY") if OS.is_debug_build() else ""
	if home != "":
		_look(_home, home)
	elif relay == "":
		_search()
		relay = Servers.current()
	if relay != "":
		_look(_net, relay)


## The servers' addresses are kept, for typing a code.
func stop() -> void:
	running = false
	_searching = false
	_knocked = null
	_udp.close()
	_probe.cancel_request()
	for place: Place in [_home, _net]:
		place.link.leave()
		place.answered = false
		place.games = []
		place.problem = ""
		place.again = -1.0
	_say_trouble("")


## Where to open Sneak on a phone, or "" if no server has answered.
func address() -> String:
	var base := _home.base if _home.answered else _net.base if _net.answered else ""
	return base.trim_prefix("wss://").trim_prefix("ws://")


## Where a typed code could belong. This Wi-Fi comes first, so that a game here can't be
## mistaken for a stranger's with the same number.
func servers() -> Array[String]:
	var list: Array[String] = []
	for place: Place in [_home, _net]:
		if place.base != "":
			list.append(place.base)
	return list


func knock(id: String) -> void:
	for place: Place in [_home, _net]:
		if place.games.any(func(g: Dictionary) -> bool: return g.id == id):
			_knocked = place
			place.link.send({"t": "knock", "id": id})


## Stops waiting to be let in.
func cancel() -> void:
	if _knocked:
		_look(_knocked, _knocked.base)
	_knocked = null


func _search() -> void:
	_searching = true
	_searched_for = 0.0
	_search_t = 0.0
	_udp.close()
	_udp.set_broadcast_enabled(true)
	_udp.bind(0)


func _found(at: String) -> void:
	_searching = false
	_udp.close()
	_look(_home, at)


func _look(place: Place, base: String) -> void:
	place.base = base
	place.again = -1.0
	place.link.look_nearby(base)


func _say_trouble(text: String) -> void:
	if text != _trouble:
		_trouble = text
		trouble.emit(text)


func _process(delta: float) -> void:
	if not running:
		return
	for place: Place in [_home, _net]:
		if place.again >= 0.0:
			place.again -= delta
			if place.again < 0.0:
				_look(place, place.base)
	if _searching:
		_ask_around(delta)
	var answered := _home.answered or _net.answered
	_silent = 0.0 if answered else _silent + delta
	if answered:
		_say_trouble("")
	elif _home.problem + _net.problem != "":
		_say_trouble(_home.problem if _home.problem != "" else _net.problem)
	elif _silent > OFFLINE_AFTER:
		_say_trouble("Can’t find a server yet.\nIs the headset online?" if _net.base != "" else "Can’t find a server on this Wi-Fi.\nIf yours is on the internet, set its address below.")


func _ask_around(delta: float) -> void:
	_searched_for += delta
	_search_t -= delta
	if _search_t <= 0.0:
		_search_t = 1.0
		_udp.set_dest_address("255.255.255.255", DISCOVERY_PORT)
		_udp.put_packet("SNEAK_DISCOVER".to_utf8_buffer())
		# For networks that block broadcasts: a server reached over the USB cable
		# with `adb reverse tcp:8797 tcp:8797`.
		if _searched_for > 3.0 and _probe.get_http_client_status() == HTTPClient.STATUS_DISCONNECTED:
			_probe.request("http://127.0.0.1:%d/api/hello" % HTTP_PORT)
	while _udp.get_available_packet_count() > 0:
		var parts := _udp.get_packet().get_string_from_utf8().strip_edges().split(" ")
		if parts[0] == "SNEAK_HERE" and parts.size() > 1:
			_found("ws://%s:%d" % [_udp.get_packet_ip(), int(parts[1])])
			return


func _on_message(m: Dictionary, place: Place) -> void:
	match m.get("t"):
		"nearby":
			place.answered = true
			place.problem = ""
			place.games = m.get("games", [])
			_list()
		"knocking":
			if place == _knocked:
				knocking.emit(int(m.get("number", 0)))
		"refused":
			if place == _knocked:
				_knocked = null
				refused.emit(str(m.get("why")))


func _on_lost(place: Place) -> void:
	_gone(place)
	if place == _home and place.link._fails > 2 and OS.get_environment("SNEAK_HOME") == "":
		place.link.leave()  # it may come back at another address
		place.base = ""
		_search()


func _on_refused(_why: String, reason: String, place: Place) -> void:
	place.problem = reason
	place.again = CHECK_AGAIN
	_gone(place)


func _gone(place: Place) -> void:
	place.answered = false
	place.games = []
	_list()
	if place == _knocked:
		_knocked = null
		refused.emit("gone")


func _list() -> void:
	games.emit(_home.games + _net.games)
