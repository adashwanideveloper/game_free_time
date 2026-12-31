## What the sky does during a run. Each hour has its own weather, and it changes what the hunters notice.
extends RefCounted

const KINDS := {
	"CLEAR": {"cloud": 0.0, "rain": 0.0, "fog": 0.0, "storm": 0.0},
	"OVERCAST": {"cloud": 0.85, "rain": 0.0, "fog": 0.12, "storm": 0.0},
	"RAIN": {"cloud": 0.8, "rain": 0.65, "fog": 0.18, "storm": 0.0},
	"STORM": {"cloud": 1.0, "rain": 1.0, "fog": 0.28, "storm": 1.0},
	"FOG": {"cloud": 0.6, "rain": 0.0, "fog": 1.0, "storm": 0.0},
}
const ODDS := ["CLEAR", "CLEAR", "CLEAR", "OVERCAST", "OVERCAST", "RAIN", "RAIN", "RAIN", "STORM", "FOG", "FOG"]
const ADVICE := {"RAIN": "They hear less in the rain.", "STORM": "The storm covers your steps.", "FOG": "Fog. They cannot see far."}
const TURN := 0.15  ## the share of an hour a change takes

var hours: Array[String] = ["CLEAR"]
var now := {"cloud": 0.0, "rain": 0.0, "fog": 0.0, "storm": 0.0}


func setup(seed_number: int, count: int) -> void:
	var random := RandomNumberGenerator.new()
	random.seed = seed_number
	hours = ["CLEAR"]
	while hours.size() < count:
		var next: String = ODDS[random.randi() % ODDS.size()]
		if next != hours.back():
			hours.append(next)
	update(0.0)


func hold(kind: String) -> void:
	hours = [kind]
	update(1.0)


func kind(at: float) -> String:
	return hours[clampi(int(at), 0, hours.size() - 1)]


## `at` is the number of hours since the run began.
func update(at: float) -> void:
	var from: Dictionary = KINDS[kind(at - 1.0)]
	var to: Dictionary = KINDS[kind(at)]
	var t := smoothstep(0.0, TURN, at - floorf(at)) if at < hours.size() else 1.0
	for part: String in now:
		now[part] = lerpf(from[part], to[part], t)


func hearing() -> float:
	return 1.0 - 0.5 * now["rain"]


func sight() -> float:
	return 1.0 - 0.5 * now["fog"] - 0.1 * now["rain"]
