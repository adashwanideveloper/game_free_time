## The ground floor of a building: real windows, doors to the street and the alley, and a home,
## shop, diner, office, clinic or car park to run through, search and hide in.
extends RefCounted

const HEIGHT := 3.7  ## the ceiling
const DOOR := 2.4
const KINDS := {
	"home": ["", "", ""],
	"shop": ["PAWN SHOP", "HARDWARE", "GUNS & TACKLE", "PHARMACY", "CLOCKS", "MARKET", "LAUNDRY", "LIQUOR"],
	"diner": ["24H DINER", "NOODLE BAR", "KARAOKE", "BAR", "COFFEE", "PIZZA"],
	"garage": ["GARAGE", "PARKING"],
	"office": ["VESPER GROUP", "NOTARY", "LOANS", "INSURANCE", "TRAVEL", "LAWYERS", "ACCOUNTS", "ESTATES", "TRANSLATIONS", "ARCHIVE", "SURVEYORS", "PATENTS"],
	"clinic": ["ST. AGNES"],
}
const STORY := ["CLOCKS", "GARAGE", "GUNS & TACKLE", "HARDWARE", "NOTARY", "PAWN SHOP", "ST. AGNES", "VESPER GROUP", "24H DINER"]  ## places the story goes to are never dark
const GOODS := ["5e2a24", "8a7340", "33505f", "3f5844", "a39d8f", "544058", "7d4f33", "24262c"]
## What lies about, by the name or kind of the place: weapon, u, height, v, first night.
const LOOT := {
	"PAWN SHOP": [["pistol", -3.4, 1.07, -5.0, 1], ["ammo", -3.4, 1.07, -3.2, 1]],
	"HARDWARE": [["crowbar", -3.4, 1.07, -5.0, 1], ["machete", -3.4, 1.07, -3.4, 1]],
	"GUNS & TACKLE": [["rifle", -3.4, 1.07, -4.4, 2], ["ammo", -3.4, 1.07, -3.0, 1], ["ammo", -3.4, 1.07, -5.7, 1]],
	"garage": [["grenade", -8.2, 0.42, 4.4, 1], ["launcher", -8.1, 0.40, -4.6, 3]],
	"home": [["bat", -5.0, 0.80, -8.3, 1]],
	"diner": [["ammo", -3.6, 1.07, -5.0, 1]],
	"office": [["ammo", 3.6, 0.80, 4.0, 1], ["pistol", 3.2, 0.80, -4.0, 2]],
	"clinic": [["ammo", 3.0, 1.07, 3.0, 1], ["ammo", -6.0, 0.80, -8.2, 1]],
}

var city: Node3D
var lot: Vector3
var corner: Vector2
var lit := 1.0
var room := 0
var title := ""
var _kind := ""
var _tone := Color.WHITE
var _stone := Color.WHITE
var _curtain := Color.WHITE
var _random: RandomNumberGenerator


func _init(of_city: Node3D, random: RandomNumberGenerator) -> void:
	city = of_city
	_random = random


## A place in the building: u and v grow towards the two streets, -9 to 9.
func _at(u: float, y: float, v: float) -> Vector3:
	return lot + Vector3(u * corner.x, y, v * corner.y)


func _box(material: String, u: float, y: float, v: float, wide: float, high: float, deep: float, color: Color) -> void:
	city._on(material).box(_at(u, y, v), Vector3(wide, high, deep), Color(color, lit))


func _block(u: float, v: float, wide: float, high: float, deep: float) -> void:
	city._wall(_at(u, high * 0.5, v), Vector3(wide, high, deep))


func build(at: Vector3, facing: Vector2, kind: String, name: String, stone: Color, wall_color: Color, tall: float) -> void:
	lot = at
	corner = facing
	title = name
	lit = 1.0 if _random.randf() < 0.80 or room < 8 or title in STORY else 0.08
	if kind == "clinic":
		lit = 0.08
	_kind = kind
	var tone: Color = [Color(0.95, 0.9, 0.8), Color(0.62, 0.75, 0.72), Color(0.85, 0.6, 0.45), Color(0.8, 0.82, 0.86)][_random.randi() % 4]
	tone = tone * 0.72
	if kind == "garage":
		tone = Color(0.6, 0.6, 0.59)
	if kind == "clinic":
		tone = Color(0.42, 0.52, 0.47)
	if kind == "home":
		tone = [Color(0.50, 0.42, 0.34), Color(0.36, 0.42, 0.40), Color(0.46, 0.34, 0.30)][_random.randi() % 3]
	tone.a = 1.0
	_tone = tone
	_curtain = [Color(0.34, 0.12, 0.10), Color(0.16, 0.22, 0.24), Color(0.38, 0.32, 0.22), Color(0.20, 0.24, 0.17)][_random.randi() % 4]
	for side in 4:
		var out := Vector3(0, 0, 1).rotated(Vector3.UP, side * PI / 2)
		var right := Vector3.UP.cross(out)
		if out.x * corner.x + out.z * corner.y > 0.5:
			_street_side(lot + out * 9.0, right, out, kind, stone)
		else:
			_alley_side(lot + out * 9.0, right, out, wall_color)
	city._on("indoor_wood" if kind == "home" or kind == "office" else ("indoor_floor" if kind != "garage" else "indoor_asphalt")).quad(lot + Vector3(-9, 0.02, 9), Vector3(18, 0, 0), Vector3(0, 0, -18), Color(0.95, 0.93, 0.9, lit) if kind != "garage" else Color(1.5, 1.5, 1.5, lit))
	city._on("indoor_ceiling").quad(lot + Vector3(-9, HEIGHT, -9), Vector3(18, 0, 0), Vector3(0, 0, 18), Color(0.75, 0.75, 0.74, lit))
	for side in 4:
		var out := Vector3(0, 0, 1).rotated(Vector3.UP, side * PI / 2)
		if out.x * corner.x + out.z * corner.y < 0.5:
			_inner_wall(lot + out * 8.86, Vector3.UP.cross(out), out)
	city._wall(lot + Vector3(0, (HEIGHT + tall) * 0.5, 0), Vector3(18, tall - HEIGHT, 18))
	for u in [-4.5, 4.5]:
		for v in [-4.5, 4.5]:
			if kind == "home":
				# A shade on a cord.
				_box("steel", u, HEIGHT - 0.35, v, 0.02, 0.7, 0.02, Color(0.1, 0.1, 0.1))
				_box("indoor_item", u, HEIGHT - 0.78, v, 0.44, 0.20, 0.44, Color(0.42, 0.33, 0.22))
				if lit > 0.5:
					city._on("lamp_warm").box(_at(u, HEIGHT - 0.87, v), Vector3(0.36, 0.03, 0.36), Color.WHITE)
				continue
			_box("steel", u, HEIGHT - 0.05, v, 0.36, 0.08, 2.5, Color(0.6, 0.6, 0.6))
			if lit > 0.5:
				city._on("tube").box(_at(u, HEIGHT - 0.10, v), Vector3(0.22, 0.04, 2.3), Color.WHITE)
	if lit > 0.5:
		city._lamps.append(_at(0, 3.3, 0))
	match kind:
		"shop":
			_shop()
		"diner":
			_diner()
		"garage":
			_garage()
		"home":
			_home()
		"office":
			_office()
		"clinic":
			_clinic()
	for item: Array in LOOT.get(name, LOOT.get(kind, [])):
		if (item[0] == "bat" and room > 0 and _random.randf() < 0.5) or (item[0] == "ammo" and _random.randf() < 0.35 and room > 5):
			continue
		if item[0] == "launcher" and city._used.get("garage", 0) > 2:
			continue
		city.lay(item[0], _at(item[1], item[2], item[3]), _random.randf_range(0.2, 1.2), room)
		city.loot.back()["from"] = item[4]




# --- Walls ------------------------------------------------------------------------------

## A window from one side to the other. Homes and offices have a sill and curtains, shops are all glass.
func _pane(at: Vector3, right: Vector3, out: Vector3, from: float, to: float) -> void:
	var middle := at + right * (from + to) * 0.5 - out * 0.16
	var wide := to - from
	var turn := atan2(out.x, out.z)
	var private := _kind in ["home", "office", "clinic"]
	var sill := 0.95 if private else 0.45
	var top := 2.55 if private else 3.1
	city._on("stone").box(middle + Vector3(0, sill * 0.5, 0), Vector3(wide, sill, 0.32), _stone * 0.6, turn)
	city._wall(middle + Vector3(0, sill * 0.5, 0), Vector3(wide, sill, 0.3), turn)
	if private:
		city._on("stone").box(middle + Vector3(0, (top + 3.1) * 0.5, 0), Vector3(wide, 3.1 - top, 0.32), _stone * 0.75, turn)
		city._on("stone").box(middle + out * 0.1 + Vector3(0, sill, 0), Vector3(wide + 0.1, 0.08, 0.36), _stone, turn)
	city._on("pane").quad(middle - right * wide * 0.5 + Vector3(0, sill, 0), right * wide, Vector3(0, top - sill, 0), Color.WHITE)
	city._glass(middle + Vector3(0, (sill + top) * 0.5, 0), Vector3(wide, top - sill, 0.12), turn)
	var frame := Color(0.10, 0.10, 0.11)
	for y in [sill + 0.03, top - 0.03]:
		city._on("steel").box(middle + Vector3(0, y, 0), Vector3(wide, 0.07, 0.10), frame, turn)
	for x in [-0.5, 0.0, 0.5]:
		if x != 0.0 or wide > 2.0:
			city._on("steel").box(middle + right * x * (wide - 0.06) + Vector3(0, (sill + top) * 0.5, 0), Vector3(0.06, top - sill, 0.10), frame, turn)
	if private:
		var cloth := Color(_curtain, lit)
		var share := 0.5 if _random.randf() < 0.22 else _random.randf_range(0.14, 0.24)
		for side: float in [-1.0, 1.0]:
			var folds := maxi(3, int(wide * share / 0.13))
			for i in folds:
				var x := side * (wide * 0.5 - (i + 0.5) * wide * share / folds)
				city._on("indoor_item").box(middle + right * x - out * (0.27 + 0.05 * (i % 2)) + Vector3(0, 1.52, 0), Vector3(wide * share / folds, 2.6, 0.07), Color(cloth * (1.0 if i % 2 else 0.72), lit), turn)


func _street_side(at: Vector3, right: Vector3, out: Vector3, kind: String, stone: Color) -> void:
	var turn := atan2(out.x, out.z)
	city._on("stone").box(at - out * 0.16 + Vector3(0, (3.1 + city.GROUND) * 0.5, 0), Vector3(18, city.GROUND - 3.1, 0.32), stone * 0.7, turn)
	_stone = stone
	var door := 1 + _random.randi() % 2
	# The inside of the front is painted like the other walls.
	for part: Array in [[3.1, HEIGHT, 9.0]] if kind != "garage" else []:
		city._on("indoor_wall").quad(at + right * part[2] - out * 0.345 + Vector3(0, part[0], 0), -right * part[2] * 2.0, Vector3(0, part[1] - part[0], 0), Color(_tone, lit))
	for i in 5:
		if kind == "garage" and i == 2:
			continue
		var x := clampf(-9.0 + i * 4.5, -8.7, 8.7)
		city._on("stone").box(at + right * x - out * 0.16 + Vector3(0, 1.55, 0), Vector3(0.6, 3.1, 0.34), stone * 0.8, turn)
		city._wall(at + right * x - out * 0.16 + Vector3(0, 1.55, 0), Vector3(0.6, 3.1, 0.3), turn)
		if kind != "garage":
			city._on("indoor_wall").box(at + right * x - out * 0.345 + Vector3(0, 1.55, 0), Vector3(0.64, 3.1, 0.05), Color(_tone, lit), turn)
	for i in 4:
		var from := -9.0 + i * 4.5 + 0.3
		var to := from + 3.9
		if kind == "garage" and i in [1, 2]:
			continue
		if i == door and kind != "garage":
			_pane(at, right, out, from, from + 1.95 - DOOR * 0.5)
			_pane(at, right, out, to - 1.95 + DOOR * 0.5, to)
		else:
			_pane(at, right, out, from, to)
			if kind in ["home", "office", "clinic"]:
				city._on("indoor_wall").box(at + right * (from + to) * 0.5 - out * 0.335 + Vector3(0, 0.475, 0), Vector3(to - from, 0.95, 0.03), Color(_tone, lit), turn)
				city._on("indoor_wall").box(at + right * (from + to) * 0.5 - out * 0.335 + Vector3(0, 2.83, 0), Vector3(to - from, 0.56, 0.03), Color(_tone, lit), turn)


func _alley_side(at: Vector3, right: Vector3, out: Vector3, color: Color) -> void:
	var turn := atan2(out.x, out.z)
	for part: Rect2 in [Rect2(0, 0, 8.2, city.GROUND), Rect2(9.8, 0, 8.2, city.GROUND), Rect2(8.2, 2.4, 1.6, city.GROUND - 2.4)]:
		city._on("facade").quad(at + right * (part.position.x - 9.0) + Vector3(0, part.position.y, 0), right * part.size.x, Vector3(0, part.size.y, 0), color, part)
	for way: float in [-1.0, 1.0]:
		city._wall(at + right * way * 4.9 - out * 0.15 + Vector3(0, 1.8, 0), Vector3(8.2, 3.6, 0.3), turn)
		city._on("steel").box(at + right * way * 0.84 - out * 0.12 + Vector3(0, 1.2, 0), Vector3(0.10, 2.4, 0.42), Color(0.2, 0.2, 0.2), turn)
	city._on("steel").box(at - out * 0.12 + Vector3(0, 2.42, 0), Vector3(1.78, 0.10, 0.42), Color(0.2, 0.2, 0.2), turn)
	# The door itself stands open, against the wall.
	var leaf := at + right * 0.86 + out * 0.45
	var wood := [Color(0.10, 0.12, 0.11), Color(0.14, 0.08, 0.06), Color(0.09, 0.10, 0.13)][_random.randi() % 3] as Color
	city._on("paint").box(leaf + Vector3(0, 1.15, 0), Vector3(0.05, 2.3, 0.9), wood, turn)
	for y: float in [0.62, 1.62]:
		for side: float in [-1.0, 1.0]:
			city._on("paint").box(leaf + right * side * 0.03 + Vector3(0, y, 0), Vector3(0.02, 0.78, 0.66), wood * 1.5, turn)
	for side: float in [-1.0, 1.0]:
		city._on("steel").box(leaf + out * 0.36 + right * side * 0.06 + Vector3(0, 1.05, 0), Vector3(0.05, 0.03, 0.14), Color(0.7, 0.7, 0.7), turn)


func _inner_wall(at: Vector3, right: Vector3, out: Vector3) -> void:
	var paint := Color(_tone, lit)
	for part: Array in [[-9.0, -0.8, 0.0, HEIGHT], [0.8, 9.0, 0.0, HEIGHT], [-0.8, 0.8, 2.4, HEIGHT]]:
		city._on("indoor_wall").quad(at + right * part[1] + Vector3(0, part[2], 0), -right * (part[1] - part[0]), Vector3(0, part[3] - part[2], 0), paint)
		if part[2] == 0.0:
			city._on("indoor_item").box(at + right * (part[0] + part[1]) * 0.5 - out * 0.02 + Vector3(0, 0.08, 0), Vector3(part[1] - part[0], 0.16, 0.05), Color(0.12, 0.11, 0.10, lit), atan2(out.x, out.z))


# --- Furniture ---------------------------------------------------------------------------

## A scanned model, its front towards (du, dv). `wall` is false for what you can walk through.
func _stand(name: String, u: float, v: float, du: float, dv: float, y := 0.0, wall := true, size := 1.0) -> void:
	var turn := atan2(du * corner.x, dv * corner.y)
	city._put(name, _at(u, y + 0.02, v), turn, size, lit < 0.5)
	if wall:
		var box: Vector3 = city._props[name]["mesh"].get_aabb().size * size
		city._wall(_at(u, y + box.y * 0.5, v), Vector3(box.x, box.y, box.z), turn)


## An inner wall from one point to another, with doorways where the list says.
func _part(u: float, v: float, to_u: float, to_v: float, doors: Array = []) -> void:
	var along := Vector2(to_u - u, to_v - v)
	var long := along.length()
	var way := along / long
	var paint := Color(_tone * 0.9, lit)
	var from := 0.0
	var gaps := doors.duplicate()
	gaps.append(long + 0.9)
	for gap: float in gaps:
		var to := minf(gap - 0.9, long)
		if to - from > 0.05:
			var middle := Vector2(u, v) + way * (from + to) * 0.5
			var size := Vector3(absf(way.x) * (to - from) + 0.16 * absf(way.y), HEIGHT, absf(way.y) * (to - from) + 0.16 * absf(way.x))
			city._on("indoor_wall").box(_at(middle.x, HEIGHT * 0.5, middle.y), size, paint)
			_box("indoor_item", middle.x, 0.08, middle.y, size.x + 0.03, 0.16, size.z + 0.03, Color(0.10, 0.09, 0.08))
			_block(middle.x, middle.y, size.x, HEIGHT, size.z)
		if gap < long:
			var over := Vector2(u, v) + way * gap
			var lintel := Vector3(absf(way.x) * 1.8 + 0.16 * absf(way.y), HEIGHT - 2.2, absf(way.y) * 1.8 + 0.16 * absf(way.x))
			city._on("indoor_wall").box(_at(over.x, 2.2 + lintel.y * 0.5, over.y), lintel, paint)
			city._wall(_at(over.x, 2.2 + lintel.y * 0.5, over.y), lintel)
			for side: float in [-0.93, 0.93]:
				var post := over + way * side
				_box("indoor_item", post.x, 1.1, post.y, 0.10 + 0.1 * absf(way.y), 2.24, 0.10 + 0.1 * absf(way.x), Color(0.16, 0.12, 0.09))
		from = gap + 0.9


func _clue(u: float, y: float, v: float) -> void:
	city.clues.append({"position": _at(u, y, v), "room": room})


func _locker(u: float, v: float) -> void:
	var metal := Color(0.30, 0.38, 0.42)
	_box("indoor_item", u, 1.03, v, 0.8, 2.06, 1.1, metal)
	_box("indoor_item", u + 0.41, 1.03, v - 0.27, 0.03, 1.94, 0.50, metal * 1.25)
	_box("indoor_item", u + 0.41, 1.03, v + 0.27, 0.03, 1.94, 0.50, metal * 1.25)
	for slot in 4:
		for way in [-0.27, 0.27]:
			_box("indoor_item", u + 0.43, 1.55 + slot * 0.07, v + way, 0.01, 0.02, 0.30, Color(0.02, 0.02, 0.02))
	_box("steel", u + 0.45, 1.05, v - 0.06, 0.03, 0.16, 0.03, Color(0.8, 0.8, 0.8))
	_block(u, v, 0.8, 2.06, 1.1)
	city.hides.append({"position": _at(u, 0, v), "front": _at(u + 1.15, 0, v), "kind": "locker"})


func _aid(u: float) -> void:
	city._first_aid(_at(u, 0, -8.75), 0.0 if corner.y > 0 else PI)


func _shelf(u: float, v: float) -> void:
	var wood := Color(0.32, 0.31, 0.30)
	_box("indoor_item", u, 0.85, v, 4.4, 1.7, 0.05, wood)
	for level in 4:
		var y := 0.12 + level * 0.44
		_box("indoor_item", u, y, v, 4.4, 0.05, 0.72, wood * 0.8)
		if level == 3:
			continue
		for side in [-1.0, 1.0]:
			var x := -2.1
			while x < 2.0:
				var wide := _random.randf_range(0.16, 0.42)
				if _random.randf() < 0.86:
					_box("indoor_item", u + x + wide * 0.5, y + 0.03 + 0.15, v + side * 0.19, wide * 0.92, _random.randf_range(0.18, 0.34), 0.24, Color(GOODS[_random.randi() % GOODS.size()]) * _random.randf_range(0.8, 1.3))
				x += wide
	for end in [-2.2, 2.2]:
		_box("indoor_item", u + end, 0.85, v, 0.05, 1.7, 0.72, wood)
	_block(u, v, 4.45, 1.7, 0.72)


func _counter(u: float, v: float, long: float, wood: Color) -> void:
	_box("indoor_item", u, 0.5, v, 0.7, 1.0, long, wood)
	_box("indoor_item", u, 1.03, v, 0.82, 0.06, long + 0.1, wood * 0.5)
	_box("indoor_item", u, 1.20, v - long * 0.3, 0.38, 0.28, 0.42, Color(0.08, 0.08, 0.09))
	_block(u, v, 0.8, 1.06, long)


func _fridges(v: float) -> void:
	for i in 3:
		var u := -7.4 + i * 1.15
		_box("indoor_item", u, 1.05, v, 1.1, 2.1, 0.75, Color(0.75, 0.77, 0.8))
		if lit > 0.5:
			city._on("cooler").box(_at(u, 1.1, v + 0.36), Vector3(0.92, 1.7, 0.06), Color.WHITE)
			for level in 4:
				for bottle in 6:
					_box("indoor_item", u - 0.37 + bottle * 0.148, 0.46 + level * 0.42, v + 0.40, 0.08, 0.26, 0.05, Color(GOODS[(bottle + level * 2 + i) % GOODS.size()]) * 0.7)
	_block(-6.25, v, 3.45, 2.1, 0.8)


func _rug(u: float, v: float, wide: float, deep: float) -> void:
	_box("indoor_item", u, 0.03, v, wide, 0.02, deep, _curtain * 0.8)
	_box("indoor_item", u, 0.035, v, wide - 0.3, 0.02, deep - 0.3, Color(0.42, 0.36, 0.27))
	_box("indoor_item", u, 0.04, v, wide - 0.5, 0.02, deep - 0.5, _curtain)


func _picture(u: float, v: float, du: float, dv: float, y := 1.25) -> void:
	_stand("picture", u, v, du, dv, y, false, 1.15)


func _home() -> void:
	# Bedroom, a child's room and a kitchen round one long living room.
	_part(-4, 9, -4, 2)
	_part(-9, 2, -4, 2, [3.0])
	_part(-9, -2, -2, -2)
	_part(-2, -2, -2, -9, [3.0])
	_part(4, -4, 9, -4)
	_part(4, -4, 4, -9, [2.0])
	_stand("sofa_long" if _random.randf() < 0.6 else "sofa", 6.0, 7.4, 0, -1)
	_stand("coffee_table", 6.0, 5.9, 1, 0)
	_stand("nightstand", 6.0, 3.3, 0, 1)
	_stand("tv", 6.0, 3.3, 0, 1, 0.62, false)
	_stand("armchair", 8.1, 5.6, -1, 0)
	_stand("dining_table", -1.0, 5.2, 0, 1)
	for seat: Array in [[-1.6, 4.1, 1], [-0.4, 4.1, 1], [-1.6, 6.3, -1], [-0.4, 6.3, -1]]:
		_stand("dining_chair", seat[0], seat[1], 0, seat[2], 0.0, false)
	_rug(6.0, 5.6, 3.6, 2.8)
	_rug(-1.0, 5.2, 3.4, 3.4)
	_rug(-6.4, 6.0, 1.6, 2.6)
	_rug(0.6, 0.4, 5.0, 1.6)
	_stand("clock", -3.65, 3.0, 1, 0)
	_stand("armchair", -1.2, -1.4, 0.4, 1)
	_stand("nightstand", 0.0, -1.5, 0, 1)
	_stand("radio", 0.0, -1.5, 0.2, 1, 0.62, false)
	_picture(3.90, -7.6, -1, 0)
	_stand("cabinet", 6.2, -3.3, 0, 1)
	_stand("bookshelf", 2.9, -3.0, -1, 0)
	_picture(-3.90, 5.4, 1, 0)
	_picture(-3.90, 7.0, 1, 0)
	_picture(-1.90, -7.2, 1, 0)
	# The bedroom.
	_stand("bed", -7.7, 6.0, 1, 0)
	_stand("nightstand", -8.5, 4.6, 1, 0)
	_stand("drawers", -4.45, 5.0, -1, 0)
	_picture(-8.80, 6.0, 1, 0, 1.75)
	_locker(-8.4, 7.9)
	# The child's.
	_stand("daybed", -7.6, -8.4, 0, 1)
	_stand("desk", -4.6, -8.3, 0, 1)
	_stand("dining_chair", -4.6, -7.4, 0, -1, 0.0, false)
	_stand("bookshelf", -8.5, -4.6, 1, 0)
	_picture(-5.5, -2.1, 0, -1)
	# The kitchen.
	_stand("stove", 8.3, -8.4, 0, 1)
	_box("indoor_item", 6.4, 0.45, -8.45, 2.9, 0.9, 0.6, Color(0.30, 0.33, 0.33))
	_box("indoor_item", 6.4, 0.93, -8.43, 3.0, 0.05, 0.66, Color(0.14, 0.13, 0.12))
	_box("indoor_item", 6.4, 2.0, -8.6, 2.9, 0.7, 0.35, Color(0.30, 0.33, 0.33))
	_block(6.4, -8.45, 3.0, 0.95, 0.66)
	_box("indoor_item", 8.45, 0.95, -5.1, 0.7, 1.9, 0.75, Color(0.62, 0.62, 0.60))
	_block(8.45, -5.1, 0.7, 1.9, 0.75)
	_stand("stool", 6.0, -6.0, 0, 1)
	_aid(5.0)
	_clue(-8.5, 0.66, 4.6)
	_clue(-4.3, 0.82, -8.2)
	_clue(-1.0, 0.80, 5.2)


func _office() -> void:
	_part(-9, 3, -3, 3, [4.0])
	_part(-3, 3, -3, 9)
	for u: float in [3.2, 6.8]:
		for v: float in [-6.8, -4.0, 4.0, 6.8]:
			_stand("desk", u, v, 0, 1)
			_stand("dining_chair", u, v - 0.9, 0, 1, 0.0, false)
			if _random.randf() < 0.5:
				_stand("radio" if _random.randf() < 0.4 else "cardboard", u + 0.5, v, 0, 1, 0.80, false, 0.9)
	for v: float in [-7.6, -5.8, -4.0]:
		_stand("shelves", -8.5, v, 1, 0)
	_stand("cabinet", -5.0, -8.2, 0, 1)
	# The boss has a door, and a clock.
	_stand("desk", -6.0, 6.4, 0, -1)
	_stand("armchair", -6.0, 7.6, 0, -1)
	_stand("clock", -8.5, 5.0, 1, 0)
	_picture(-8.80, 7.0, 1, 0, 1.5)
	_locker(-8.4, -2.4)
	_locker(-8.4, 1.7)
	_aid(2.4)
	_clue(-5.7, 0.82, 6.4)
	_clue(3.4, 0.82, 4.0)


func _clinic() -> void:
	_part(-9, -2, -3, -2, [4.0])
	_part(-3, -2, -3, -9)
	_part(-9, 2, -3, 2, [4.0])
	_part(-3, 2, -3, 9)
	_part(4, -4, 9, -4, [2.0])
	_part(4, -4, 4, -9)
	_counter(3.0, 3.0, 3.6, Color(0.24, 0.30, 0.28))
	_stand("till", 3.0, 4.2, 1, 0, 1.06, false, 0.8)
	for v: float in [4.0, 6.4]:
		_stand("bench", 7.6, v, -1, 0)
	for v: float in [4.4, 7.0]:
		_stand("daybed", -7.7, v, 0, 1)
		_stand("nightstand", -6.2, v, 0, 1)
	_stand("wheelchair", -4.2, 7.6, -0.6, -0.8, 0.0, false)
	_stand("wheelchair", 0.7, 6.8, 0.3, 1, 0.0, false)
	_stand("desk", -6.0, -8.2, 0, 1)
	_stand("shelves", -8.5, -4.6, 1, 0)
	_stand("shelves", -8.5, -6.0, 1, 0)
	_stand("clock", -3.45, -4.5, -1, 0)
	_stand("daybed", 7.6, -8.2, 0, 1)
	_stand("recorder", 6.3, -8.4, 0, 1, 0.75, false)
	_stand("nightstand", 6.3, -8.4, 0, 1)
	_stand("wheelchair", 1.8, -7.6, -0.4, 1, 0.0, false)
	_locker(-8.4, -7.4)
	_locker(-8.4, 2.8)
	_aid(1.9)
	_aid(-1.8)
	_clue(-5.6, 0.82, -8.1)
	_clue(6.3, 0.66, -8.2)
	_clue(-6.2, 0.66, 4.4)


func _shop() -> void:
	for v in [2.7, 5.6]:
		_shelf(4.0, v)
		_shelf(-4.0, v)
	_shelf(4.0, -2.7)
	_shelf(4.0, -5.6)
	_counter(-3.4, -4.2, 3.6, Color(0.24, 0.17, 0.12))
	_stand("till", -3.4, -2.7, 1, 0, 1.06, false, 0.75)
	if title in ["MARKET", "LIQUOR", "PHARMACY", "LAUNDRY"]:
		_fridges(-8.4)
	else:
		for u: float in [-7.8, -6.5]:
			_stand("shelves", u, -8.5, 0, 1)
		_stand("cabinet", -4.6, -8.2, 0, 1)
		_stand("radio", -7.8, -8.4, 0, 1, 0.98, false)
	if title == "CLOCKS":
		for u: float in [2.6, 3.6, 4.6, 5.6]:
			_stand("clock", u, -8.5, 0, 1)
		_stand("clock", 8.0, -4.4, -1, 0)
	_clue(-3.4, 1.08, -4.1)
	_locker(-8.4, -3.4)
	_locker(-8.4, 7.6)
	_aid(1.9)


func _diner() -> void:
	var seat := Color(GOODS[_random.randi() % 4])
	for u in [-5.6, -2.9, 3.0, 5.7]:
		for v in [3.4, 6.6] if u < 0 else [-6.4, -3.2, 3.2, 6.4]:
			_box("indoor_item", u, 0.76, v, 0.85, 0.05, 1.25, Color(0.55, 0.53, 0.50))
			_box("steel", u, 0.38, v, 0.09, 0.76, 0.09, Color(0.5, 0.5, 0.5))
			for way: float in [-1.0, 1.0]:
				_box("indoor_item", u + way * 0.78, 0.24, v, 0.5, 0.46, 1.25, seat * 0.8)
				_box("indoor_item", u + way * 1.0, 0.72, v, 0.12, 0.75, 1.25, seat)
			_box("indoor_item", u, 0.86, v - 0.2, 0.08, 0.16, 0.08, Color(0.7, 0.1, 0.08))
			_block(u, v, 2.1, 1.1, 1.25)
			for way: float in [-1.0, 1.0]:
				if way < 0 or absf(u) > 4.0:
					city.seats.append({"position": _at(u + way * 0.72, 0.02, v), "turn": atan2(way * corner.x, 0.0)})
	_counter(-3.6, -4.6, 5.2, Color(0.20, 0.11, 0.09))
	_stand("till", -3.6, -2.6, 1, 0, 1.06, false, 0.75)
	for i in 5:
		_stand("stool", -2.6, -6.7 + i * 1.05, 1, 0, 0.0, false)
	_clue(-3.6, 1.08, -4.0)
	_fridges(-8.4)
	_locker(-8.4, -3.2)
	_locker(-8.4, 7.4)
	_aid(1.9)


func _garage() -> void:
	for u in [-1.0, 1.0]:
		for v in [-1.0, 1.0]:
			_box("indoor_bare", u * 7.6, HEIGHT * 0.5, v * 1.9, 0.5, HEIGHT, 0.5, Color(0.8, 0.8, 0.78))
			_box("indoor_item", u * 7.6, 0.6, v * 1.9, 0.52, 1.2, 0.52, Color(0.75, 0.55, 0.08))
			_block(u * 7.6, v * 1.9, 0.5, 3.6, 0.5)
			for slot: float in [2.6, 5.2]:
				if _random.randf() < 0.75:
					var turn := 0.0 if v * corner.y > 0 else PI
					city._car(_at(u * slot, 0.02, v * 4.2), turn, "van" if slot < 3.0 and _random.randf() < 0.5 else "car")
	_stand("crate_army", -8.2, -4.6, 1, 0)
	_stand("crate", -8.2, 4.4, 1, 0)
	for v: float in [-3.6, 3.4]:
		_stand("barrel", -8.4, v, 1, 0)
	_stand("tyre", -8.3, 2.7, 1, 0, 0.0, false)
	_locker(-8.4, 6.6)
	_locker(-8.4, -6.8)
	_aid(-4.6)
	_clue(-8.2, 0.38, 4.1)
