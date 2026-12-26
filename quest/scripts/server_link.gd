class_name ServerLink
extends Node
## One connection to the server. After a drop it reconnects by itself.

signal received(message: Dictionary)
signal admitted(id: String, resume: String)  # let in: connect again with enter()
signal refused(why: String, reason: String)
signal lost  # dropped; it tries again by itself

const PROTOCOL := 4  # see server/keys.js
const PING := "{\"t\":\"ping\"}"
const REPLACED := 4001
const REFUSED := 4000  # the server explained why; don't retry
const RETRY_MOST := 8.0
const ASK_AFTER := 10.0  # seconds of silence before asking if the server is still there
const PATIENCE := 8.0

var active := false

var _socket: WebSocketPeer
var _base := ""
var _game := ""  # the code, and after joining the game's own id
var _resume := ""
var _looking := false  # not in a game yet: asking which ones are nearby
var _joined := false
var _retry_t := -1.0
var _fails := 0
var _quiet := 0.0
var _asked := false


## base is like "ws://192.168.1.20:8797" or "wss://example.com". `game` is a code, or an id with its key.
func enter(base: String, game: String, resume := "") -> void:
	leave()
	_base = base
	_game = game
	_resume = resume
	_looking = false
	_open()


func look_nearby(base: String) -> void:
	leave()
	_base = base
	_looking = true
	_open()


func leave() -> void:
	active = false
	_joined = false
	_retry_t = -1.0
	_fails = 0
	if _socket:
		_socket.close()
		_socket.poll()
		_socket = null


func is_open() -> bool:
	return active and _socket and _socket.get_ready_state() == WebSocketPeer.STATE_OPEN


## Where the present mission's rooms are, and the key that opens them.
func rooms_address() -> String: return "%s/building/%s" % [_base.replace("wss://", "https://").replace("ws://", "http://"), _game]
func rooms_key() -> String: return _resume


func send(message: Dictionary) -> void:
	if is_open():
		_socket.send_text(JSON.stringify(message))


func _open() -> void:
	active = true
	_quiet = 0.0
	_asked = false
	_socket = WebSocketPeer.new()
	_socket.inbound_buffer_size = 1024 * 1024
	var query := "role=nearby" if _looking else "role=quest&game=%s&resume=%s" % [_game, _resume]
	if _socket.connect_to_url("%s/ws?v=%d&%s" % [_base, PROTOCOL, query]) != OK:
		_try_later()


func _try_later() -> void:
	_retry_t = minf(1.0 * pow(2.0, _fails), RETRY_MOST)
	_fails += 1
	lost.emit()


func _process(delta: float) -> void:
	if not active:
		return
	if _retry_t >= 0.0:
		_retry_t -= delta
		if _retry_t < 0.0:
			_open()
		return
	_socket.poll()
	_quiet += delta
	match _socket.get_ready_state():
		WebSocketPeer.STATE_OPEN:
			while active and _socket.get_available_packet_count() > 0:
				_quiet = 0.0
				_asked = false
				_receive(JSON.parse_string(_socket.get_packet().get_string_from_utf8()))
			if active and _quiet > ASK_AFTER + PATIENCE:
				_give_up()
			elif active and _quiet > ASK_AFTER and not _asked:
				_asked = true
				_socket.send_text(PING)
		WebSocketPeer.STATE_CONNECTING:
			if _quiet > PATIENCE:
				_give_up()
		WebSocketPeer.STATE_CLOSED:
			_on_closed(_socket.get_close_code(), _socket.get_close_reason())


func _give_up() -> void:
	_socket.close(-1)  # at once, since nobody is there to say goodbye to
	_on_closed(-1, "")


func _on_closed(code: int, reason: String) -> void:
	if code == REPLACED:
		_refuse("taken", "Another headset has joined this game.")
	elif code == REFUSED and reason != "":
		_refuse(reason.get_slice(": ", 0), reason.substr(reason.find(": ") + 2))
	elif _looking or _joined:
		_try_later()
	else:
		_refuse("unreachable", "Couldn’t reach the server. Try again in a moment.")


func _receive(message: Variant) -> void:
	if not message is Dictionary:
		return
	match str(message.get("t")):
		"admitted":
			leave()
			admitted.emit(str(message.get("id")), str(message.get("resume")))
			return
		"joined":
			_joined = true
			_fails = 0
			_resume = str(message.get("resume", ""))
			_game = str(message.get("id", _game))
		"nearby":
			_fails = 0
	received.emit(message)


func _refuse(why: String, reason: String) -> void:
	leave()
	refused.emit(why, reason)
