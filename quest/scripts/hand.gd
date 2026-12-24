class_name Hand
extends Node3D
## One Touch controller, shown as a black hand cut from flat facets. The fingertip
## presses things, and the finger points at them from further away.

signal crouch_pressed  # A or X

const TIP := Vector3(0, 0, -0.035)  # the fingertip, just ahead of the controller
const PULL_ON := 0.45
const PULL_OFF := 0.25

var side := "right"
var aim := XRController3D.new()
var pull := 0.0  # trigger, 0 to 1
var pulled := false
var just_pulled := false
var stick := Vector2.ZERO
var tip := Vector3.ZERO  # smoothed, global
var last_tip := Vector3.ZERO  # a frame ago
var tracked := false
var simulated := false  # set by tests that run without a headset

var _was_tracked := false
var _raw := Vector3.ZERO
var _velocity := Vector3.ZERO
var _hint := Label3D.new()


func setup(which: String) -> Hand:
	side = which
	name = which.capitalize() + "Hand"
	aim.tracker = StringName(which + "_hand")
	aim.pose = &"aim"
	aim.button_pressed.connect(func(button: String) -> void:
		if button == "ax_button":
			crouch_pressed.emit())
	add_child(aim)
	_build()
	return self


func pulse(strength := 0.35, seconds := 0.02) -> void:
	aim.trigger_haptic_pulse("haptic", 0.0, strength, seconds, 0.0)


## What the buttons do, floating over the hand. "" hides it.
func hint(text: String) -> void:
	_hint.text = text


func update(delta: float) -> void:
	tracked = simulated or aim.get_is_active() and aim.get_has_tracking_data()
	visible = tracked
	if not simulated:
		pull = aim.get_float("trigger") if tracked else 0.0
		stick = aim.get_vector2("primary") if tracked else Vector2.ZERO
	var was := pulled
	pulled = tracked and pull > (PULL_OFF if pulled else PULL_ON)
	just_pulled = pulled and not was
	last_tip = tip
	if tracked:
		_smooth_tip(aim.global_transform * TIP, delta)
	_was_tracked = tracked


## Steady when the hand moves slowly, quick when it moves fast ("one euro" filter).
func _smooth_tip(raw: Vector3, delta: float) -> void:
	if not _was_tracked or raw.distance_to(_raw) > 0.4 or delta <= 0.0:
		_raw = raw
		tip = raw
		last_tip = raw
		_velocity = Vector3.ZERO
		return
	_velocity = _velocity.lerp((raw - _raw) / delta, _alpha(1.0, delta))
	_raw = raw
	tip = tip.lerp(raw, _alpha(4.0 + 40.0 * _velocity.length(), delta))


static func _alpha(cutoff: float, delta: float) -> float:
	return 1.0 / (1.0 + 1.0 / (TAU * cutoff * delta))


## The player was moved, so the fingertip didn't travel through anything.
func jump(by: Vector3) -> void:
	tip += by
	last_tip += by
	_raw += by


func _build() -> void:
	var black := ShaderMaterial.new()
	black.shader = preload("res://shaders/crystal.gdshader")
	black.set_shader_parameter("dark", Color(0.03, 0.03, 0.035))
	black.set_shader_parameter("light", Color(0.27, 0.27, 0.29))
	black.set_shader_parameter("shine", Color(0.8, 0.8, 0.84))
	var s := 1.0 if side == "right" else -1.0
	# Pieces along -z: [from, to, radius at each end, flatness]
	for piece: Array in [
		[Vector3(0, -0.004, 0.035), Vector3(0, 0, -0.035), 0.0095, 0.006, 1.0],  # pointing finger
		[Vector3(0, -0.012, 0.105), Vector3(0, -0.008, 0.03), 0.034, 0.03, 0.6],  # palm
		[Vector3(0.004 * s, -0.014, 0.17), Vector3(0, -0.012, 0.1), 0.026, 0.024, 0.8],  # wrist
		[Vector3(-0.026 * s, -0.018, 0.085), Vector3(-0.034 * s, -0.022, 0.025), 0.013, 0.008, 1.0],  # thumb
		[Vector3(0.012 * s, -0.012, 0.034), Vector3(0.012 * s, -0.036, 0.018), 0.0105, 0.009, 1.0],  # curled fingers
		[Vector3(0.024 * s, -0.013, 0.04), Vector3(0.023 * s, -0.036, 0.028), 0.0095, 0.008, 1.0],
	]:
		var length: float = piece[0].distance_to(piece[1])
		var node := MeshInstance3D.new()
		node.mesh = Guard.stack([[0.0, piece[2] * 0.9, piece[2] * 0.9 * piece[4], 0], [length * 0.35, piece[2], piece[2] * piece[4], 0], [length * 0.9, piece[3], piece[3] * piece[4], 0], [length, piece[3] * 0.5, piece[3] * 0.5 * piece[4], 0]], 6, 3)
		node.material_override = black
		var up: Vector3 = (piece[1] - piece[0]).normalized()
		var across := Vector3.RIGHT.slide(up).normalized()
		node.transform = Transform3D(Basis(across, up, across.cross(up)), piece[0])
		aim.add_child(node)
	_hint.font_size = 40
	_hint.pixel_size = 0.0004
	_hint.outline_size = 14
	_hint.outline_modulate = Color.WHITE
	_hint.modulate = Color(0.05, 0.05, 0.05)
	_hint.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_hint.position = Vector3(0, 0.06, 0.03)
	aim.add_child(_hint)
