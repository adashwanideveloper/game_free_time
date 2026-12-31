## Plays the effects and mixes the music. Everything in assets/audio comes from tools/art/audio.py.
extends Node

const EFFECTS := ["step0", "step1", "step2", "swoosh", "swoosh_heavy", "hit", "hit_heavy", "hurt", "thud", "click", "lid", "reveal", "beep", "radio", "cash", "heal", "caught", "thunder"]
const LOUDNESS := {"step": -15.0, "swoosh": -10.0, "swoosh_heavy": -8.0, "click": -10.0, "beep": -10.0, "radio": -9.0, "hurt": -5.0, "reveal": -2.0, "cash": -6.0}
const LOOPS := {"city": -13.0, "rain": -15.0, "music_quiet": -10.0, "music_hunt": -9.0, "music_chase": -6.0, "heart": -4.0}
const SILENT := -60.0

var mood := ""  ## "", "quiet", "hunt" or "chase"
var raining := 0.0
var indoors := false
var heartbeat := false
var ears: Node3D
var _sounds := {}
var _voices: Array[AudioStreamPlayer] = []
var _loops := {}
var _next := 0
var _random := RandomNumberGenerator.new()


func _ready() -> void:
	for effect in EFFECTS:
		_sounds[effect] = load("res://assets/audio/%s.ogg" % effect)
	for i in 14:
		var voice := AudioStreamPlayer.new()
		add_child(voice)
		_voices.append(voice)
	for loop in LOOPS:
		var stream: AudioStreamOggVorbis = load("res://assets/audio/%s.ogg" % loop)
		stream.loop = true
		var player := AudioStreamPlayer.new()
		player.stream = stream
		player.volume_db = SILENT
		add_child(player)
		_loops[loop] = player


func play(sound_name: String, volume_db := 0.0) -> void:
	var stream: AudioStream = _sounds.get("step%d" % (_random.randi() % 3) if sound_name == "step" else sound_name)
	if stream == null:
		return
	var voice := _voices[_next % _voices.size()]
	_next += 1
	voice.stream = stream
	voice.volume_db = volume_db + float(LOUDNESS.get(sound_name, -3.0))
	voice.pitch_scale = 1.0 if sound_name in ["reveal", "beep", "cash", "caught"] else _random.randf_range(0.92, 1.08)
	voice.play()


## Something happening out in the street. Footsteps behind you should be heard.
func play_at(sound_name: String, at: Vector3) -> void:
	if ears == null:
		return
	var far := ears.global_position.distance_to(at)
	if far < 38.0:
		play(sound_name, (7.0 if sound_name == "step" else 0.0) - far * 0.72)


func _process(delta: float) -> void:
	var wanted := {"city": LOOPS["city"] - (8.0 if indoors else 0.0), "rain": LOOPS["rain"] + 5.0 * raining - (11.0 if indoors else 0.0) if raining > 0.05 else SILENT, "heart": LOOPS["heart"] if heartbeat else SILENT}
	for name in ["quiet", "hunt", "chase"]:
		wanted["music_" + name] = LOOPS["music_" + name] if mood == name else SILENT
	for loop in _loops:
		var player: AudioStreamPlayer = _loops[loop]
		var goal: float = wanted[loop]
		# Loud things arrive quickly and leave slowly.
		player.volume_db = move_toward(player.volume_db, goal, delta * (90.0 if goal > player.volume_db else 24.0))
		if player.volume_db > SILENT and not player.playing:
			player.play()
		elif player.volume_db <= SILENT and player.playing:
			player.stop()
