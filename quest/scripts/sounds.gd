class_name Sounds
extends Node
## Sounds that aren't at a place: the player's own steps, buttons and news. Guards and
## doors have their own players and take streams from here. tools/make-sounds.mjs makes
## the files.

const LEVELS := {"step": -16.0, "hover": -22.0, "tap": -10.0, "hum": -30.0, "heart": -6.0}

static var _streams := {}

var _players := {}
var _hum := AudioStreamPlayer.new()


static func get_stream(which: String) -> AudioStream:
	if not _streams.has(which):
		_streams[which] = load("res://sounds/%s.wav" % which)
	return _streams[which]


func _ready() -> void:
	var hum := get_stream("hum") as AudioStreamWAV
	hum.loop_mode = AudioStreamWAV.LOOP_FORWARD
	hum.loop_end = hum.data.size() / 2
	_hum.stream = hum
	_hum.volume_db = LEVELS.hum
	add_child(_hum)


func hum(on: bool) -> void:
	if on != _hum.playing:
		_hum.playing = on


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
