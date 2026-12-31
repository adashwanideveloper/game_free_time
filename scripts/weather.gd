## What the sky does. It turns slowly, and it changes what the hunters see and hear.
extends RefCounted

const KINDS := {
	"CLEAR": {"cloud": 0.0, "rain": 0.0, "fog": 0.0, "storm": 0.0},
	"OVERCAST": {"cloud": 0.85, "rain": 0.0, "fog": 0.12, "storm": 0.0},
	"RAIN": {"cloud": 0.8, "rain": 0.65, "fog": 0.18, "storm": 0.0},
	"STORM": {"cloud": 1.0, "rain": 1.0, "fog": 0.28, "storm": 1.0},
	"DEAD": {"cloud": 0.9, "rain": 0.0, "fog": 0.75, "storm": 0.0},
	"FOG": {"cloud": 0.6, "rain": 0.0, "fog": 1.0, "storm": 0.0},
}
const TURN := 12.0  ## seconds a change takes

var kind := "CLEAR"
var now := {"cloud": 0.0, "rain": 0.0, "fog": 0.0, "storm": 0.0}


func turn(to: String) -> void:
	kind = to


## At once, without waiting for the clouds.
func hold(to: String) -> void:
	kind = to
	now = KINDS[to].duplicate()


func ease(delta: float) -> void:
	for part: String in now:
		now[part] = move_toward(now[part], KINDS[kind][part], delta / TURN)


func hearing() -> float:
	return 1.0 - 0.5 * now["rain"]


func sight() -> float:
	return 1.0 - 0.5 * now["fog"] - 0.1 * now["rain"]
