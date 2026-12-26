class_name Sounds
extends Node
## Sounds that aren't at a place: the player's own steps, buttons and news. Guards and
## doors have their own players and take streams from here. tools/make-sounds.mjs makes
## the files.

const LEVELS := {"step": -16.0, "hover": -22.0, "tap": -10.0, "hum": -25.0, "heart": -6.0, "latch": -12.0, "rattle": -8.0, "door": -8.0, "boot-up": -14.0}
const LOOPS := ["hum", "ring", "beeper", "whistle", "muzak", "buzz"]
const PLACES := 8  # at once

static var _streams := {}

var _players := {}
var _places: Array[AudioStreamPlayer3D] = []
var _far := 0
var _hum := AudioStreamPlayer.new()


static func get_stream(which: String) -> AudioStream:
	if not _streams.has(which):
		var s: AudioStreamWAV = load("res://sounds/%s.wav" % which)
		if which in LOOPS:
			s.loop_mode = AudioStreamWAV.LOOP_FORWARD
			s.loop_end = roundi(s.get_length() * s.mix_rate)
		_streams[which] = s
	return _streams[which]


func _ready() -> void:
	_hum.stream = get_stream("hum")
	_hum.volume_db = LEVELS.hum
	add_child(_hum)
	for i in PLACES:
		var p := AudioStreamPlayer3D.new()
		p.unit_size = 3.0
		p.max_distance = 16.0
		add_child(p)
		_places.append(p)


func hum(on: bool) -> void:
	if on != _hum.playing:
		_hum.playing = on


## At a place: doors that somebody else opens, and what falls and scrapes.
func play_at(which: String, at: Vector3, volume := -4.0, pitch := 1.0) -> void:
	_far = (_far + 1) % PLACES
	var p := _places[_far]
	p.stream = get_stream(which)
	p.global_position = at
	p.volume_db = volume
	p.pitch_scale = pitch
	p.play()


func play(which: String, pitch := 1.0) -> void:
	if not _players.has(which):
		var p := AudioStreamPlayer.new()
		p.stream = get_stream(which)
		p.volume_db = LEVELS.get(which, -4.0)
		p.max_polyphony = 3
		add_child(p)
		_players[which] = p
	_players[which].pitch_scale = pitch
	_players[which].play()
