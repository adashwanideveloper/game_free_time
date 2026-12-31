## Every weapon in the city, and what the player carries.
extends RefCounted

## kind: melee, gun, throw or rocket. Damage is per blow or bullet; reach in metres.
const ALL := {
	"fists": {"name": "FISTS", "kind": "melee", "icon": "fist", "moves": [
		{"clip": "Punch_Jab", "time": 0.44, "hit": 0.17, "damage": 7.0},
		{"clip": "Punch_Cross", "time": 0.50, "hit": 0.18, "damage": 8.0},
		{"clip": "Melee_Hook", "time": 0.72, "hit": 0.25, "damage": 14.0}], "reach": 1.7},
	"bat": {"name": "BASEBALL BAT", "kind": "melee", "icon": "blade", "grip": -0.12, "moves": [
		{"clip": "Sword_Regular_A", "time": 0.78, "hit": 0.34, "damage": 24.0},
		{"clip": "Sword_Regular_B", "time": 0.80, "hit": 0.32, "damage": 26.0}], "reach": 2.1},
	"crowbar": {"name": "CROWBAR", "kind": "melee", "icon": "blade", "grip": -0.18, "moves": [
		{"clip": "Sword_Regular_A", "time": 0.62, "hit": 0.26, "damage": 21.0},
		{"clip": "Sword_Regular_B", "time": 0.64, "hit": 0.26, "damage": 22.0}], "reach": 1.9},
	"machete": {"name": "MACHETE", "kind": "melee", "icon": "blade", "grip": -0.08, "blade": true, "moves": [
		{"clip": "Sword_Regular_A", "time": 0.62, "hit": 0.27, "damage": 34.0},
		{"clip": "Sword_Regular_B", "time": 0.62, "hit": 0.26, "damage": 34.0},
		{"clip": "Sword_Regular_C", "time": 0.80, "hit": 0.32, "damage": 48.0}], "reach": 2.0},
	"pistol": {"name": "PISTOL", "kind": "gun", "icon": "gun", "mag": 8, "most": 48, "damage": 36.0, "rate": 0.30, "reload": 1.5, "sound": "shot_pistol", "spread": 0.012, "kick": 0.022},
	"rifle": {"name": "HUNTING RIFLE", "kind": "gun", "icon": "gun", "mag": 5, "most": 25, "damage": 115.0, "rate": 1.15, "reload": 2.4, "sound": "shot_rifle", "spread": 0.003, "kick": 0.055},
	"grenade": {"name": "GRENADE", "kind": "throw", "icon": "blast", "mag": 1, "most": 5, "damage": 170.0, "rate": 1.2, "reload": 0.0, "radius": 6.5},
	"launcher": {"name": "BAZOOKA", "kind": "rocket", "icon": "blast", "mag": 1, "most": 4, "damage": 340.0, "rate": 1.0, "reload": 3.0, "sound": "shot_rocket", "radius": 7.5, "kick": 0.09},
}
const ORDER := ["fists", "bat", "crowbar", "machete", "pistol", "rifle", "grenade", "launcher"]
## What comes with a weapon when you find it, and in a box of ammunition.
const FOUND := {"pistol": 16, "rifle": 10, "grenade": 2, "launcher": 2}
const BOX := {"pistol": 12, "rifle": 5, "grenade": 1, "launcher": 1}

var owned: Array[String] = ["fists"]
var current := "fists"
var loaded := {}
var spare := {}


func info() -> Dictionary:
	return ALL[current]


func kind() -> String:
	return ALL[current]["kind"]


func is_ranged() -> bool:
	return kind() != "melee"


func give(id: String) -> void:
	if id not in owned:
		owned.append(id)
		owned.sort_custom(func(a: String, b: String) -> bool: return ORDER.find(a) < ORDER.find(b))
		if FOUND.has(id):
			loaded[id] = mini(ALL[id]["mag"], FOUND[id])
			spare[id] = FOUND[id] - int(loaded[id])
	elif FOUND.has(id):
		add_ammo(id, BOX[id])


func add_ammo(id: String, count: int) -> void:
	spare[id] = mini(ALL[id]["most"], int(spare.get(id, 0)) + count)


## Fills up something you can use. Returns what it was, or "" if a box would be no use.
func open_box() -> String:
	var guns := owned.filter(func(id: String) -> bool: return FOUND.has(id) and int(spare.get(id, 0)) < int(ALL[id]["most"]))
	if guns.is_empty():
		return ""
	# The gun that is closest to empty; a rocket only when nothing else needs feeding.
	guns.sort_custom(func(a: String, b: String) -> bool: return rounds(a) * (1.0 if a != "launcher" else 9.0) / BOX[a] < rounds(b) * (1.0 if b != "launcher" else 9.0) / BOX[b])
	add_ammo(guns[0], BOX[guns[0]])
	return guns[0]


func rounds(id: String) -> int:
	return int(loaded.get(id, 0)) + int(spare.get(id, 0))


func next() -> void:
	# Empty guns are skipped, so a tap always gives something that works.
	for i in owned.size():
		current = owned[(owned.find(current) + 1) % owned.size()]
		if not is_ranged() or rounds(current) > 0:
			return


func can_reload() -> bool:
	return is_ranged() and int(loaded[current]) < int(info()["mag"]) and int(spare[current]) > 0


func reload() -> void:
	var need := mini(int(info()["mag"]) - int(loaded[current]), int(spare[current]))
	loaded[current] += need
	spare[current] -= need


func use_round() -> bool:
	if int(loaded.get(current, 0)) <= 0:
		return false
	loaded[current] -= 1
	return true


func pack() -> Dictionary:
	return {"owned": owned.duplicate(), "loaded": loaded.duplicate(), "spare": spare.duplicate(), "current": current}


func unpack(data: Dictionary) -> void:
	owned = ["fists"]
	loaded = {}
	spare = {}
	for id: String in data.get("owned", []):
		if ALL.has(id) and id not in owned:
			owned.append(id)
			if FOUND.has(id):
				loaded[id] = int(data.get("loaded", {}).get(id, 0))
				spare[id] = int(data.get("spare", {}).get(id, 0))
	current = data.get("current", "fists") if data.get("current", "fists") in owned else "fists"
