## Plays the effects and mixes the music. The recordings are listed in assets/CREDITS.md.
extends Node

## name -> how many recordings there are to choose from; 0 means a single file.
const EFFECTS := {"step_stone": 4, "step_tile": 4, "step_wood": 4, "step_wet": 4, "swoosh": 0, "swoosh_heavy": 0, "hit": 0, "hit_heavy": 0, "hit_flesh": 0, "hit_blade": 0,
	"hurt": 2, "death_man": 0, "scream": 2, "moan": 3, "shriek": 0, "death_hollow": 0, "thud": 0, "click": 0, "lid": 0, "reveal": 0, "radio": 0, "heal": 0, "caught": 0, "thunder": 0,
	"shot_pistol": 0, "shot_rifle": 0, "shot_rocket": 0, "explosion": 0, "reload": 0, "bolt": 0, "pin": 0, "bounce": 0, "empty": 0, "impact": 0, "glass": 0, "door": 0, "page": 0, "toll": 0, "tick": 0, "chime": 0}
const LOUDNESS := {"step_stone": -11.0, "step_tile": -12.0, "step_wood": -9.0, "step_wet": -17.0, "swoosh": -9.0, "swoosh_heavy": -7.0, "click": -10.0, "radio": -9.0, "hurt": -5.0, "reveal": -4.0,
	"shot_pistol": 0.0, "shot_rifle": 1.0, "shot_rocket": 1.0, "explosion": 2.0, "reload": -8.0, "bolt": -8.0, "empty": -10.0, "impact": -9.0, "page": -8.0, "tick": 2.0, "moan": -2.0, "toll": 0.0, "chime": -4.0, "scream": -5.0}
const LOOPS := {"city": -15.0, "rain": -16.0, "crowd": -13.0, "deadhour": -7.0, "whispers": -6.0, "siren": -11.0, "music_quiet": -13.0, "music_hunt": -9.0, "music_chase": -7.0, "heart": -4.0}
const STEADY := ["reveal", "caught", "toll", "chime", "tick"]  ## always at the same pitch
const SILENT := -60.0

var mood := ""  ## "", "quiet", "hunt" or "chase"
var raining := 0.0
var people := 0.0  ## how much of a crowd is near
var dead := false
var whisper := 0.0
var indoors := false
var heartbeat := false
var ears: Node3D
var _sounds := {}
var _last := {}
var _voices: Array[AudioStreamPlayer] = []
var _loops := {}
var _next := 0
var _siren := 0.0
var _random := RandomNumberGenerator.new()


func _ready() -> void:
	for effect: String in EFFECTS:
		var files: Array = []
		for i in maxi(1, EFFECTS[effect]):
			files.append(load("res://assets/audio/%s%s.ogg" % [effect, str(i) if EFFECTS[effect] > 0 else ""]))
		_sounds[effect] = files
	for i in 20:
		var voice := AudioStreamPlayer.new()
		add_child(voice)
		_voices.append(voice)
	for loop: String in LOOPS:
		var stream: AudioStreamOggVorbis = load("res://assets/audio/%s.ogg" % loop)
		stream.loop = true
		var player := AudioStreamPlayer.new()
		player.stream = stream
		player.volume_db = SILENT
		add_child(player)
		_loops[loop] = player


func play(sound_name: String, volume_db := 0.0) -> void:
	if sound_name == "whisper":
		return  # the whispering is a loop of its own
	var files: Array = _sounds[sound_name]
	# Never the same foot twice.
	var pick := _random.randi() % files.size()
	if files.size() > 1 and pick == int(_last.get(sound_name, -1)):
		pick = (pick + 1) % files.size()
	_last[sound_name] = pick
	var voice := _voices[_next % _voices.size()]
	_next += 1
	voice.stream = files[pick]
	voice.volume_db = volume_db + float(LOUDNESS.get(sound_name, -3.0)) + (_random.randf_range(-2.5, 0.5) if sound_name.begins_with("step") else 0.0)
	voice.pitch_scale = 1.0 if sound_name in STEADY else _random.randf_range(0.93, 1.07)
	voice.play()


## Something happening out in the street. Footsteps behind you should be heard.
func play_at(sound_name: String, at: Vector3, more := 0.0) -> void:
	if ears == null:
		return
	var far := ears.global_position.distance_to(at)
	if sound_name in ["explosion", "shot_pistol", "scream", "toll", "death_man", "shriek"]:
		play(sound_name, minf(0.0, more - far * 0.22))
	elif far < 38.0:
		play(sound_name, (5.0 if sound_name.begins_with("step") else 0.0) - far * 0.72)


func siren(seconds: float) -> void:
	_siren = seconds


func _process(delta: float) -> void:
	_siren = maxf(0.0, _siren - delta)
	var wanted := {
		"city": SILENT if dead else LOOPS["city"] - (9.0 if indoors else 0.0),
		"rain": LOOPS["rain"] + 5.0 * raining - (11.0 if indoors else 0.0) if raining > 0.05 and not dead else SILENT,
		"crowd": LOOPS["crowd"] - 14.0 * (1.0 - people) if people > 0.1 and not dead else SILENT,
		"deadhour": LOOPS["deadhour"] if dead else SILENT,
		"whispers": LOOPS["whispers"] - 20.0 * (1.0 - whisper) if whisper > 0.05 else SILENT,
		"siren": LOOPS["siren"] - _siren * 0.6 if _siren > 0.0 and not dead else SILENT,
		"heart": LOOPS["heart"] if heartbeat else SILENT}
	for name in ["quiet", "hunt", "chase"]:
		wanted["music_" + name] = LOOPS["music_" + name] if mood == name else SILENT
	for loop: String in _loops:
		var player: AudioStreamPlayer = _loops[loop]
		var goal: float = wanted[loop]
		# Loud things arrive quickly and leave slowly.
		player.volume_db = move_toward(player.volume_db, goal, delta * (90.0 if goal > player.volume_db else 24.0))
		if player.volume_db > SILENT and not player.playing:
			player.play()
		elif player.volume_db <= SILENT and player.playing:
			player.stop()
