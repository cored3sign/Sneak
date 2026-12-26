class_name Pad
extends Node3D
## The Grab menu. Hold grip with nothing to take in reach, and it opens in front of the
## player, staying put until grip is let go. The other hand uses it: it has the bag with
## everything found, and the settings.

signal picked(item: Dictionary)
signal comfort_chosen(on: bool)
signal leaving

const SIZE := Vector2(0.5, 0.36)
const ACROSS := 6
const SLOT := Vector2(0.074, 0.082)
const GRAY := Color(0.36, 0.36, 0.39)

var hand: Hand  # the one holding it open

var _pages := {}  # name -> Node3D
var _buttons := {}
var _slots: Array[RayButton] = []
var _names: Array[Label3D] = []
var _items: Array[Dictionary] = []
var _icons: Array[Node3D] = []
var _floor := Label3D.new()
var _clock := Label3D.new()
var _empty := Label3D.new()
var _about := Label3D.new()


func _ready() -> void:
	visible = false
	add_child(RayButton.backing(SIZE, Vector2.ZERO))
	for page in ["main", "settings", "ask"]:
		_pages[page] = Node3D.new()
		add_child(_pages[page])
	for def in [[_floor, -0.235, HORIZONTAL_ALIGNMENT_LEFT, 60], [_clock, 0.235, HORIZONTAL_ALIGNMENT_RIGHT, 72]]:
		_label(def[3], 0.00045, def[0])
		def[0].horizontal_alignment = def[2]
		def[0].position = Vector3(def[1], 0.146, 0)
		_pages.main.add_child(def[0])
	for i in ACROSS * 2:
		var at := Vector2(-0.2 + i % ACROSS * 0.08, 0.075 - i / ACROSS * 0.1)
		var b := RayButton.new().setup("", str(i), SLOT.x, false, SLOT.y)
		b.position = Vector3(at.x, at.y, 0)
		b.note = i
		b.pressed.connect(func(_v: String) -> void: picked.emit(_items[i]))
		_pages.main.add_child(b)
		_slots.append(b)
		var l := _label(30, 0.00036)
		l.position = Vector3(0, -0.032, 0.001)
		l.width = 195
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.line_spacing = -8
		b.add_child(l)
		_names.append(l)
	_label(46, 0.00042, _empty)
	_empty.text = "Your bag is empty.\nWhat you find goes in here."
	_empty.modulate = GRAY
	_empty.position.y = 0.03
	_pages.main.add_child(_empty)
	_button("main", "settings", "Settings", Vector2(-0.12, -0.138), 0.22)
	_button("main", "leave", "Leave game", Vector2(0.12, -0.138), 0.22)

	var title := _label(64, 0.0005)
	title.text = "Settings"
	title.position.y = 0.143
	_pages.settings.add_child(title)
	_button("settings", "comfort", "", Vector2(0, 0.06), 0.36)
	_label(40, 0.00042, _about)
	_about.modulate = GRAY
	_about.position.y = -0.02
	_about.width = 1000
	_about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_pages.settings.add_child(_about)
	_button("settings", "back", "Back", Vector2(0, -0.13), 0.15)

	var question := _label(68, 0.0005)
	question.text = "Leave this game?"
	question.position.y = 0.06
	_pages.ask.add_child(question)
	_button("ask", "yes", "Leave", Vector2(-0.1, -0.03), 0.18, true)
	_button("ask", "no", "Stay", Vector2(0.1, -0.03), 0.18)
	show_comfort()
	_show("main")


## Opens in the line of sight, within arm's reach.
func open(by: Hand, cam: Transform3D) -> void:
	hand = by
	var ahead := -cam.basis.z
	var flat := Vector2(ahead.x, ahead.z)
	if flat.length() < 0.2:
		flat = Vector2(cam.basis.y.x, cam.basis.y.z)  # looking straight up or down
	flat = flat.normalized()
	var pitch := clampf(asin(clampf(ahead.y, -1.0, 1.0)), deg_to_rad(-35.0), deg_to_rad(15.0))
	var at := cam.origin + Vector3(flat.x * cos(pitch), sin(pitch), flat.y * cos(pitch)) * 0.47 + Vector3.DOWN * 0.04
	global_transform = Transform3D(Basis.looking_at(at - cam.origin), at)
	_show("main")
	visible = true


func close() -> void:
	visible = false
	hand = null


## Over the card, or just in front of it: something let go of here goes into the bag.
func covers(at: Vector3) -> bool:
	if not visible:
		return false
	var p := global_transform.affine_inverse() * at
	return absf(p.x) < SIZE.x / 2.0 and absf(p.y) < SIZE.y / 2.0 and p.z > -0.14 and p.z < 0.16


func is_full() -> bool:
	return _items.size() >= _slots.size()


func slot(i: int) -> RayButton: return _slots[i]
func button(which: String) -> RayButton: return _buttons[which]


## What's in the bag, with a picture of each. `worn` is what the player has on.
func show_bag(items: Array[Dictionary], worn: bool) -> void:
	_items = items.slice(0, _slots.size())
	for icon in _icons:
		icon.queue_free()
	_icons.clear()
	_empty.visible = items.is_empty()
	for i in _slots.size():
		var b := _slots[i]
		b.visible = i < _items.size()
		if not b.visible:
			continue
		var item := _items[i]
		var on: bool = worn and item.k == "slippers"
		b.set_strong(on)
		_names[i].text = Models.title(item) + ("\n(on)" if on else "")
		_names[i].modulate = Color.WHITE if on else Color(0.05, 0.05, 0.05)
		var icon := Node3D.new()
		var model := Models.make(item, item.get("level"))
		var box: Vector3 = Models.SIZES[item.k]
		var flat: bool = box.y < 0.02
		var k := 0.05 / maxf(maxf(box.x, box.z), box.y)
		model.position = -Vector3(0, box.y / 2.0, 0) * k
		model.scale = Vector3.ONE * k
		icon.add_child(model)
		icon.rotation = Vector3(PI / 2.0, 0, 0) if flat else Vector3(0.45, 0.6, 0)
		icon.position = Vector3(0, 0.008, 0.004 if flat else 0.026)
		Models.light(icon, Vector3.ONE * 1.1)
		b.add_child(icon)
		_icons.append(icon)


func show_floor(text: String) -> void:
	_floor.text = text


func show_clock(text: String) -> void:
	_clock.text = text


func show_comfort() -> void:
	_buttons.comfort.say("Comfort mode: %s" % ("on" if Settings.comfort else "off"))
	_buttons.comfort.set_strong(Settings.comfort)
	_about.text = "The left stick doesn’t walk. Push the right one forward to jump, or take real steps." if Settings.comfort else "The left stick walks. If that makes you queasy, turn comfort mode on to only jump and take real steps."


func _show(page: String) -> void:
	for p: String in _pages:
		_pages[p].visible = p == page


func _press(action: String) -> void:
	match action:
		"settings": _show("settings")
		"comfort":
			comfort_chosen.emit(not Settings.comfort)
			show_comfort()
		"leave": _show("ask")
		"yes": leaving.emit()
		"no", "back": _show("main")


func _button(page: String, value: String, text: String, at: Vector2, width: float, strong := false) -> RayButton:
	var b := RayButton.new().setup(text, value, width, strong)
	b.position = Vector3(at.x, at.y, 0)
	b.pressed.connect(_press)
	_pages[page].add_child(b)
	_buttons[value] = b
	return b


static func _label(font_size: int, pixel: float, label := Label3D.new()) -> Label3D:
	label.font_size = font_size
	label.pixel_size = pixel
	label.outline_size = 0
	label.modulate = Color(0.04, 0.04, 0.04)
	return label
