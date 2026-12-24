class_name GameFinder
extends Node
## Finds Sneak's server on the same Wi-Fi, and the games on it that have room for a
## headset.

signal games(list: Array)  # [{ id, name }]
signal knocking(number: int)
signal refused(why: String)  # "no" from the host, or "gone" if they can't answer
signal let_in(base: String, id: String, resume: String)
signal trouble(text: String)  # "" once it's over

const HTTP_PORT := 8797
const DISCOVERY_PORT := 8798
const OFFLINE_AFTER := 6.0

var base := ""  # the server's address, once found
var running := false

var _link := ServerLink.new()
var _udp := PacketPeerUDP.new()
var _probe := HTTPRequest.new()
var _searching := false
var _search_t := 0.0
var _silent := 0.0
var _troubled := false


func _ready() -> void:
	add_child(_link)
	_link.received.connect(_on_message)
	_link.admitted.connect(func(id: String, resume: String) -> void: let_in.emit(base, id, resume))
	_link.refused.connect(func(_why: String, reason: String) -> void: _trouble(reason))
	_link.lost.connect(func() -> void:
		games.emit([])
		if _link._fails > 2 and OS.get_environment("SNEAK_HOME") == "":
			_search())  # it may come back at another address
	_probe.timeout = 1.5
	_probe.request_completed.connect(func(result: int, code: int, _h: PackedStringArray, body: PackedByteArray) -> void:
		if _searching and result == HTTPRequest.RESULT_SUCCESS and code == 200 and "sneak" in body.get_string_from_utf8():
			_found("ws://127.0.0.1:%d" % HTTP_PORT))
	add_child(_probe)


func start() -> void:
	stop()
	running = true
	# Tests bring their own server, so they never meet a real one.
	var home := OS.get_environment("SNEAK_HOME") if OS.is_debug_build() else ""
	if home != "":
		_found(home)
	else:
		_search()


## The server's address is kept, for typing a code.
func stop() -> void:
	running = false
	_searching = false
	_silent = 0.0
	_udp.close()
	_probe.cancel_request()
	_link.leave()
	_trouble("")


func knock(id: String) -> void:
	_link.send({"t": "knock", "id": id})


## Stops waiting to be let in.
func cancel() -> void:
	_link.look_nearby(base)


func _search() -> void:
	_link.leave()
	_searching = true
	_silent = 0.0
	_search_t = 0.0
	_udp.close()
	_udp.set_broadcast_enabled(true)
	_udp.bind(0)


func _found(at: String) -> void:
	_searching = false
	_udp.close()
	base = at
	_trouble("")
	_link.look_nearby(base)


func _trouble(text: String) -> void:
	if text != "" or _troubled:
		_troubled = text != ""
		trouble.emit(text)


func _process(delta: float) -> void:
	if not running or not _searching:
		return
	_silent += delta
	_search_t -= delta
	if _silent > OFFLINE_AFTER and not _troubled:
		_trouble("Can’t find the server yet.\nIs it running on a computer on this Wi-Fi?")
	if _search_t <= 0.0:
		_search_t = 1.0
		_udp.set_dest_address("255.255.255.255", DISCOVERY_PORT)
		_udp.put_packet("SNEAK_DISCOVER".to_utf8_buffer())
		# For networks that block broadcasts: a server reached over the USB cable
		# with `adb reverse tcp:8797 tcp:8797`.
		if _silent > 3.0 and _probe.get_http_client_status() == HTTPClient.STATUS_DISCONNECTED:
			_probe.request("http://127.0.0.1:%d/api/hello" % HTTP_PORT)
	while _udp.get_available_packet_count() > 0:
		var parts := _udp.get_packet().get_string_from_utf8().strip_edges().split(" ")
		if parts[0] == "SNEAK_HERE" and parts.size() > 1:
			_found("ws://%s:%d" % [_udp.get_packet_ip(), int(parts[1])])
			return


func _on_message(m: Dictionary) -> void:
	match m.get("t"):
		"nearby": games.emit(m.get("games", []))
		"knocking": knocking.emit(int(m.get("number", 0)))
		"refused": refused.emit(str(m.get("why")))
