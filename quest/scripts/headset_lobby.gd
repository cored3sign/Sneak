class_name HeadsetLobby
extends Floater
## The menu in the headset: ask to join a game nearby or type its code, and then wait
## for the host to start.

signal join(code: String)
signal knock(id: String)
signal gave_up  # stopped waiting to be let in
signal leaving
signal server_typed(address: String)
signal server_dropped  # back to the built-in one, or none

const CODE_LENGTH := 6
const MOST_GAMES := 4
const LETTERS := ["1234567890", "qwertyuiop", "asdfghjkl-", "zxcvbnm."]
const LONGEST_ADDRESS := 80
const SERVER_PAGE := "Your server on the internet"
const INK := Color(0.04, 0.04, 0.04)

var typed := ""
var address := ""  # of a server, being typed

var _pages := {}
var _games: Array[RayButton] = []
var _listed := []
var _keys := {}
var _links := {}
var _letters := {}
var _address: Label3D
var _server_note: Label3D
var _empty: Label3D
var _note: Label3D
var _number: Label3D
var _asking: Label3D
var _code: Label3D
var _title: Label3D
var _story: Label3D


func _ready() -> void:
	distance = 0.85
	height = -0.12
	loose = 0.45
	add_child(RayButton.backing(Vector2(0.62, 0.62), Vector2(0, 0.0)))
	for page in ["games", "code", "server", "wait", "ready"]:
		_pages[page] = Node3D.new()
		add_child(_pages[page])

	_text(_pages.games, "Sneak", Vector2(0, 0.225), 170, 0.0005)
	_text(_pages.games, "Games nearby", Vector2(0, 0.14), 48, 0.0005)
	for i in MOST_GAMES:
		var b := _button(_pages.games, "", str(i), Vector2(0, 0.085 - i * 0.062), 0.5, _on_game)
		b.set_strong(true)
		_games.append(b)
	_empty = _text(_pages.games, "", Vector2(0, 0.0), 44, 0.0005)
	_empty.width = 1080
	_empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_links.code = _button(_pages.games, "Type a code instead", "code", Vector2(0, -0.17), 0.5, _on_link)
	_links.server = _button(_pages.games, "Set the server’s address", "server", Vector2(0, -0.232), 0.5, _on_link)
	_note = _text(_pages.games, "", Vector2(0, -0.285), 34, 0.0005)

	_text(_pages.code, "Game code", Vector2(0, 0.25), 48, 0.0005)
	_code = _text(_pages.code, "", Vector2(0, 0.185), 110, 0.0006)
	var keys := ["1", "2", "3", "4", "5", "6", "7", "8", "9", "Del", "0", "Join"]
	for i in keys.size():
		_keys[keys[i]] = _button(_pages.code, keys[i], keys[i], Vector2((i % 3 - 1) * 0.115, 0.105 - (i / 3) * 0.07), 0.105, _on_key)
	_links.games = _button(_pages.code, "Back", "games", Vector2(0, -0.22), 0.335, _on_link)

	_server_note = _text(_pages.server, SERVER_PAGE, Vector2(0, 0.25), 48, 0.0005)
	_address = _text(_pages.server, "", Vector2(0, 0.18), 60, 0.0005)
	for row in LETTERS.size():
		for i in LETTERS[row].length():
			var c: String = LETTERS[row][i]
			_letters[c] = _button(_pages.server, c, c, Vector2((i - 4.5) * 0.059, 0.105 - row * 0.062), 0.054, _on_letter)
	_letters["Delete"] = _button(_pages.server, "Delete", "Delete", Vector2(-0.15, -0.155), 0.28, _on_letter)
	_letters["Save"] = _button(_pages.server, "Save", "Save", Vector2(0.15, -0.155), 0.28, _on_letter)
	_links.back = _button(_pages.server, "Back", "games", Vector2(-0.15, -0.23), 0.28, _on_link)
	_letters["Forget"] = _button(_pages.server, "Remove address", "Forget", Vector2(0.15, -0.23), 0.28, _on_letter)

	_asking = _text(_pages.wait, "", Vector2(0, 0.2), 48, 0.0005)
	_number = _text(_pages.wait, "", Vector2(0, 0.055), 300, 0.0008)
	_text(_pages.wait, "The host should see the same\nnumber on their phone.", Vector2(0, -0.1), 42, 0.0005)
	_links.cancel = _button(_pages.wait, "Cancel", "cancel", Vector2(0, -0.22), 0.3, _on_link)

	_title = _text(_pages.ready, "", Vector2(0, 0.2), 100, 0.0005)
	_story = _text(_pages.ready, "", Vector2(0, 0.02), 42, 0.0005)
	_story.width = 1080
	_story.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_links.leave = _button(_pages.ready, "Leave the game", "leave", Vector2(0, -0.24), 0.32, _on_link)
	_show()
	open()


func open() -> void:
	typed = ""
	_show()
	show_games([])
	show_page("games")
	visible = true


func show_page(page: String) -> void:
	for p in _pages:
		_pages[p].visible = p == page
	if page == "server":
		var saved := Servers.saved()
		address = saved.trim_prefix("wss://")
		_letters["Forget"].visible = saved != ""
		show_server_note(SERVER_PAGE)
		_show()


func show_games(list: Array) -> void:
	_listed = list.slice(0, MOST_GAMES)
	for i in MOST_GAMES:
		_games[i].visible = i < _listed.size()
		if _games[i].visible:
			_games[i].say("Join %s’s game" % _listed[i].name)
	_empty.visible = _listed.is_empty()


## Where to create a game, or what's wrong.
func show_note(address: String, trouble: String) -> void:
	_empty.text = trouble if trouble != "" else "Looking…" if address == "" else "None yet. On a phone, open\n%s\nand create a game.\nIf it isn’t listed here, type its code." % address
	_empty.font_size = clampi(1500 / maxi(address.length(), 1), 24, 44)  # the address stays on one line
	_note.text = ""


func show_server_note(text: String) -> void:
	_server_note.text = text


func note(text: String) -> void:
	_note.text = text


func show_number(number: int) -> void:
	_number.text = str(number)
	show_page("wait")


## In the game, before it starts and after it ends.
func show_ready(title: String, story: String) -> void:
	_title.text = title
	_story.text = story
	show_page("ready")
	visible = true


func key(which: String) -> RayButton: return _keys[which]
func letter(which: String) -> RayButton: return _letters[which]
func game_button(i: int) -> RayButton: return _games[i]
func link_button(which: String) -> RayButton: return _links[which]


func _text(parent: Node3D, text: String, at: Vector2, font_size: int, pixel: float) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.font_size = font_size
	label.pixel_size = pixel
	label.outline_size = 0
	label.modulate = INK
	label.position = Vector3(at.x, at.y, 0.001)
	parent.add_child(label)
	return label


func _button(parent: Node3D, text: String, value: String, at: Vector2, width: float, on_press: Callable) -> RayButton:
	var b := RayButton.new().setup(text, value, width)
	b.position = Vector3(at.x, at.y, 0)
	b.pressed.connect(on_press)
	parent.add_child(b)
	return b


func _on_game(i: String) -> void:
	if int(i) < _listed.size():
		_asking.text = "Asking %s to let you in" % _listed[int(i)].name
		knock.emit(_listed[int(i)].id)


func _on_link(which: String) -> void:
	match which:
		"cancel": gave_up.emit()
		"leave": leaving.emit()
		_: show_page(which)


func _on_key(which: String) -> void:
	if which == "Del":
		typed = typed.left(-1)
	elif which != "Join":
		typed = (typed + which).left(CODE_LENGTH)
	elif typed.length() == CODE_LENGTH:
		join.emit(typed)
	_show()


func _on_letter(which: String) -> void:
	match which:
		"Forget":
			server_dropped.emit()
			return
		"Save":
			server_typed.emit(address)
			return
		"Delete": address = address.left(-1)
		_: address = (address + which).left(LONGEST_ADDRESS)
	show_server_note(SERVER_PAGE)
	_show()


func _show() -> void:
	_address.text = address if address != "" else "–"
	_address.font_size = clampi(2000 / maxi(address.length(), 1), 20, 60)  # it stays on one line
	_letters["Save"].set_strong(Servers.clean(address) != "")
	var shown := typed.rpad(CODE_LENGTH, "–")
	_code.text = shown.left(3) + " " + shown.right(3)
	_keys["Join"].set_strong(typed.length() == CODE_LENGTH)
