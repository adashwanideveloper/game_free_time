## Opens up the ground floor of a building: real windows, doors to the street and the alley,
## and a shop, diner or car park to run through and hide in.
extends RefCounted

const HEIGHT := 3.7  ## the ceiling
const DOOR := 2.4
const KINDS := {
	"shop": ["PHARMACY", "PAWN SHOP", "LIQUOR", "LAUNDRY", "MARKET", "HARDWARE"],
	"diner": ["24H DINER", "NOODLE BAR", "KARAOKE", "BAR"],
	"garage": ["GARAGE", "PARKING"],
}
const GOODS := ["8c2f26", "c9a13b", "2f6a8f", "3c7a4a", "c8c2b4", "7a4a86", "b8622c", "2a2c33"]

var city: Node3D
var lot: Vector3
var corner: Vector2
var lit := 1.0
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


func build(at: Vector3, facing: Vector2, kind: String, stone: Color, wall_color: Color, tall: float) -> void:
	lot = at
	corner = facing
	lit = 1.0 if _random.randf() < 0.72 else 0.08
	for side in 4:
		var out := Vector3(0, 0, 1).rotated(Vector3.UP, side * PI / 2)
		var right := Vector3.UP.cross(out)
		if out.x * corner.x + out.z * corner.y > 0.5:
			_street_side(lot + out * 9.0, right, out, kind, stone)
		else:
			_alley_side(lot + out * 9.0, right, out, wall_color)
	var tone: Color = [Color(0.95, 0.9, 0.8), Color(0.62, 0.75, 0.72), Color(0.85, 0.6, 0.45), Color(0.8, 0.82, 0.86)][_random.randi() % 4]
	if kind == "garage":
		tone = Color(0.75, 0.75, 0.74)
	_tone = tone
	city._on("indoor_floor" if kind != "garage" else "indoor_bare").quad(lot + Vector3(-9, 0.02, 9), Vector3(18, 0, 0), Vector3(0, 0, -18), Color(0.95, 0.93, 0.9, lit) if kind != "garage" else Color(0.7, 0.7, 0.7, lit))
	city._on("indoor_ceiling").quad(lot + Vector3(-9, HEIGHT, -9), Vector3(18, 0, 0), Vector3(0, 0, 18), Color(0.75, 0.75, 0.74, lit))
	for side in 4:
		var out := Vector3(0, 0, 1).rotated(Vector3.UP, side * PI / 2)
		if out.x * corner.x + out.z * corner.y < 0.5:
			_inner_wall(lot + out * 8.86, Vector3.UP.cross(out), out)
	city._wall(lot + Vector3(0, (HEIGHT + tall) * 0.5, 0), Vector3(18, tall - HEIGHT, 18))
	for u in [-4.5, 4.5]:
		for v in [-4.5, 4.5]:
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


var _tone := Color.WHITE


# --- Walls ------------------------------------------------------------------------------

func _pane(at: Vector3, right: Vector3, out: Vector3, from: float, to: float) -> void:
	var middle := at + right * (from + to) * 0.5 - out * 0.16
	var wide := to - from
	var turn := atan2(out.x, out.z)
	city._on("stone").box(middle + Vector3(0, 0.225, 0), Vector3(wide, 0.45, 0.32), Color(0.4, 0.4, 0.4), turn)
	city._wall(middle + Vector3(0, 0.225, 0), Vector3(wide, 0.45, 0.3), turn)
	city._on("pane").quad(middle - right * wide * 0.5 + Vector3(0, 0.45, 0), right * wide, Vector3(0, 2.65, 0), Color.WHITE)
	city._glass(middle + Vector3(0, 1.8, 0), Vector3(wide, 2.7, 0.12), turn)
	var frame := Color(0.10, 0.10, 0.11)
	for y in [0.48, 3.07]:
		city._on("steel").box(middle + Vector3(0, y, 0), Vector3(wide, 0.07, 0.10), frame, turn)
	for x in [-0.5, 0.0, 0.5]:
		if x != 0.0 or wide > 2.0:
			city._on("steel").box(middle + right * x * (wide - 0.06) + Vector3(0, 1.78, 0), Vector3(0.06, 2.6, 0.10), frame, turn)


func _street_side(at: Vector3, right: Vector3, out: Vector3, kind: String, stone: Color) -> void:
	var turn := atan2(out.x, out.z)
	city._on("stone").box(at - out * 0.16 + Vector3(0, (3.1 + city.GROUND) * 0.5, 0), Vector3(18, city.GROUND - 3.1, 0.32), stone * 0.7, turn)
	var door := 1 + _random.randi() % 2
	for i in 5:
		if kind == "garage" and i == 2:
			continue
		var x := clampf(-9.0 + i * 4.5, -8.7, 8.7)
		city._on("stone").box(at + right * x - out * 0.16 + Vector3(0, 1.55, 0), Vector3(0.6, 3.1, 0.34), stone * 0.8, turn)
		city._wall(at + right * x - out * 0.16 + Vector3(0, 1.55, 0), Vector3(0.6, 3.1, 0.3), turn)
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


func _alley_side(at: Vector3, right: Vector3, out: Vector3, color: Color) -> void:
	var turn := atan2(out.x, out.z)
	for part: Rect2 in [Rect2(0, 0, 8.2, city.GROUND), Rect2(9.8, 0, 8.2, city.GROUND), Rect2(8.2, 2.4, 1.6, city.GROUND - 2.4)]:
		city._on("facade").quad(at + right * (part.position.x - 9.0) + Vector3(0, part.position.y, 0), right * part.size.x, Vector3(0, part.size.y, 0), color, part)
	for way: float in [-1.0, 1.0]:
		city._wall(at + right * way * 4.9 - out * 0.15 + Vector3(0, 1.8, 0), Vector3(8.2, 3.6, 0.3), turn)
		city._on("steel").box(at + right * way * 0.84 - out * 0.12 + Vector3(0, 1.2, 0), Vector3(0.10, 2.4, 0.42), Color(0.2, 0.2, 0.2), turn)
	city._on("steel").box(at - out * 0.12 + Vector3(0, 2.42, 0), Vector3(1.78, 0.10, 0.42), Color(0.2, 0.2, 0.2), turn)
	city._on("paint").box(at + right * 0.86 + out * 0.45 + Vector3(0, 1.15, 0), Vector3(0.06, 2.3, 0.9), Color(0.14, 0.18, 0.17), turn)


func _inner_wall(at: Vector3, right: Vector3, out: Vector3) -> void:
	var paint := Color(_tone, lit)
	for part: Array in [[-9.0, -0.8, 0.0, HEIGHT], [0.8, 9.0, 0.0, HEIGHT], [-0.8, 0.8, 2.4, HEIGHT]]:
		city._on("indoor_wall").quad(at + right * part[1] + Vector3(0, part[2], 0), -right * (part[1] - part[0]), Vector3(0, part[3] - part[2], 0), paint)
		if part[2] == 0.0:
			city._on("indoor_item").box(at + right * (part[0] + part[1]) * 0.5 - out * 0.02 + Vector3(0, 0.08, 0), Vector3(part[1] - part[0], 0.16, 0.05), Color(0.12, 0.11, 0.10, lit), atan2(out.x, out.z))


# --- Furniture ---------------------------------------------------------------------------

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


func _shop() -> void:
	for v in [2.7, 5.6]:
		_shelf(4.0, v)
		_shelf(-4.0, v)
	_shelf(4.0, -2.7)
	_shelf(4.0, -5.6)
	_counter(-3.4, -4.2, 3.6, Color(0.42, 0.28, 0.17))
	_fridges(-8.4)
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
	_counter(-3.6, -4.6, 5.2, Color(0.30, 0.13, 0.11))
	for i in 5:
		_box("steel", -2.6, 0.35, -6.7 + i * 1.05, 0.06, 0.7, 0.06, Color(0.6, 0.6, 0.6))
		_box("indoor_item", -2.6, 0.73, -6.7 + i * 1.05, 0.36, 0.09, 0.36, seat)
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
			for slot in [2.6, 5.4]:
				if _random.randf() < 0.75:
					var turn := 0.0 if v * corner.y > 0 else PI
					city._car(_at(u * slot, 0.02, v * 4.8), turn, "van" if _random.randf() < 0.35 else "car")
	_locker(-8.4, 6.6)
	_locker(-8.4, -6.8)
	_aid(-3.4)
