## Builds the district from a seed: streets, buildings, alleys, cars and places to hide.
## Everything that stands still in one block becomes one mesh per material.
extends Node3D

const Surfaces := preload("res://scripts/surfaces.gd")
const Inside := preload("res://scripts/inside.gd")
const Body := preload("res://scripts/body.gd")

const PITCH := 56.0  ## from one street to the next; the shaders use the same number
const BLOCKS := 4
const HALF := PITCH * BLOCKS * 0.5  ## streets run from -HALF to HALF
const LIMIT := HALF + 7.6  ## the fence
const FRONT := 20.0  ## block centre to building line
const FLOOR := 3.3
const GROUND := 4.4
const NEAR_LIGHTS := 4
const GLOWS := {"tube": 2.4, "cooler": 0.9, "lamp_warm": 3.2, "lamp_cold": 3.2, "alarm": 4.0, "medical": 1.6}
const NEON := ["d8455a", "5fb4d8", "7fd0a0", "e8a850", "b07ad0", "e08050"]
## Every building can be entered. The first ones are the places the story needs.
const FIRST := ["home", "shop", "diner", "garage", "clinic", "office"]
const MIX := ["home", "shop", "home", "diner", "office", "home", "garage", "shop", "home", "office"]

var hides: Array[Dictionary] = []  ## {position, front, kind, taken}
var medkits: Array[Dictionary] = []  ## {position, node, used}
var loot: Array[Dictionary] = []  ## {position, id, node, taken, room}; id is a weapon or "ammo"
var clues: Array[Dictionary] = []  ## places in rooms where the story can leave something
var seats: Array[Dictionary] = []  ## {position, turn}
var starts: Array[Vector3] = []  ## open corners, good for arrivals
var rooms: Array[Dictionary] = []  ## {centre, corner, kind, name, lit, exit}
var watcher: Node3D
var power := 1.0  ## 0 in the dead hour
var _power_shown := 1.0
var grid := AStarGrid2D.new()

var _random := RandomNumberGenerator.new()
var _builders := {}
var _solids: StaticBody3D
var _panes: StaticBody3D
var _lamps: Array[Vector3] = []
var _signs: Array[Dictionary] = []
var _lamp_pool: Array[OmniLight3D] = []
var _sign_pool: Array[OmniLight3D] = []
var _chunk := ""
var _used := {}
var _cars := {}
var _props := {}  ## name -> {mesh, places}


class Builder:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var colors := PackedColorArray()
	var index := PackedInt32Array()

	func quad(corner: Vector3, u: Vector3, v: Vector3, color: Color, uv := Rect2(0, 0, 1, 1)) -> void:
		var base := points.size()
		var normal := u.cross(v).normalized()
		points.append_array([corner, corner + u, corner + u + v, corner + v])
		uvs.append_array([uv.position, uv.position + Vector2(uv.size.x, 0), uv.end, uv.position + Vector2(0, uv.size.y)])
		for i in 4:
			normals.append(normal)
			colors.append(color)
		index.append_array([base, base + 2, base + 1, base, base + 3, base + 2])

	func box(at: Vector3, size: Vector3, color: Color, turn := 0.0) -> void:
		var basis := Basis(Vector3.UP, turn)
		var x := basis.x * size.x
		var y := Vector3.UP * size.y
		var z := basis.z * size.z
		var corner := at - (x + y + z) * 0.5
		quad(corner + z, x, y, color)
		quad(corner + x, -x, y, color)
		quad(corner + x + z, -z, y, color)
		quad(corner, z, y, color)
		quad(corner + y + z, x, -z, color)
		quad(corner, x, z, color)

	func tube(from: Vector3, to: Vector3, radius: float, color: Color, sides := 8, end_radius := -1.0) -> void:
		var last := radius if end_radius < 0.0 else end_radius
		var along := (to - from).normalized()
		var side := along.cross(Vector3.RIGHT if absf(along.x) < 0.9 else Vector3.UP).normalized()
		var up := side.cross(along)
		var base := points.size()
		for i in sides + 1:
			var out := side * cos(TAU * i / sides) + up * sin(TAU * i / sides)
			points.append_array([from + out * radius, to + out * last])
			normals.append_array([out, out])
			uvs.append_array([Vector2(i, 0), Vector2(i, 1)])
			colors.append_array([color, color])
			if i < sides:
				var k := base + i * 2
				index.append_array([k, k + 1, k + 2, k + 1, k + 3, k + 2])

	func ball(at: Vector3, size: Vector3, color: Color) -> void:
		for ring in 5:
			var a := -PI / 2 + PI * ring / 5.0
			var b := -PI / 2 + PI * (ring + 1) / 5.0
			var base := points.size()
			for i in 9:
				var t := TAU * i / 8.0
				for angle: float in [a, b]:
					var out := Vector3(cos(t) * cos(angle), sin(angle), sin(t) * cos(angle))
					points.append(at + out * size)
					normals.append(out)
					uvs.append(Vector2(i, angle))
					colors.append(color)
				if i < 8:
					var k := base + i * 2
					index.append_array([k, k + 1, k + 2, k + 1, k + 3, k + 2])


func build(seed_number: int) -> void:
	_random.seed = seed_number
	_solids = StaticBody3D.new()
	_solids.collision_layer = 1
	add_child(_solids)
	_panes = StaticBody3D.new()
	_panes.collision_layer = 8  ## stops people, not eyes
	add_child(_panes)
	_wall(Vector3(0, -0.5, 0), Vector3(HALF * 2 + 60, 1, HALF * 2 + 60))
	grid.region = Rect2i(int(-LIMIT), int(-LIMIT), int(LIMIT * 2) + 1, int(LIMIT * 2) + 1)
	grid.cell_size = Vector2.ONE
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grid.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	grid.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	grid.jumping_enabled = true
	grid.update()
	for i in BLOCKS:
		for j in BLOCKS:
			_chunk = "%d/%d" % [i, j]
			_block(Vector3((i + 0.5) * PITCH - HALF, 0, (j + 0.5) * PITCH - HALF))
	_border()
	_park_cars()
	_flush()
	_lights()


# --- Pieces -----------------------------------------------------------------------------

func _on(material: String) -> Builder:
	var key := _chunk + ":" + material
	if not _builders.has(key):
		_builders[key] = Builder.new()
	return _builders[key]


func _wall(at: Vector3, size: Vector3, turn := 0.0) -> void:
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	shape.position = at
	shape.rotation.y = turn
	_solids.add_child(shape)
	if at.y - size.y * 0.5 > 1.5 or at.y + size.y * 0.5 < 0.3:
		return
	# Keep walkers half a body away from it.
	var x := absf(cos(turn)) * size.x + absf(sin(turn)) * size.z
	var z := absf(sin(turn)) * size.x + absf(cos(turn)) * size.z
	var from := Vector2i(floori(at.x - x * 0.5 - 0.42) + 1, floori(at.z - z * 0.5 - 0.42) + 1)
	var to := Vector2i(ceili(at.x + x * 0.5 + 0.42) - 1, ceili(at.z + z * 0.5 + 0.42) - 1)
	grid.fill_solid_region(Rect2i(from, to - from + Vector2i.ONE).intersection(grid.region), true)


func _glass(at: Vector3, size: Vector3, turn: float) -> void:
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	shape.position = at
	shape.rotation.y = turn
	_panes.add_child(shape)


func _block(centre: Vector3) -> void:
	_on("ground").quad(centre + Vector3(-PITCH / 2, 0, PITCH / 2), Vector3(PITCH, 0, 0), Vector3(0, 0, -PITCH), Color.WHITE)
	for x in [-1.0, 1.0]:
		for z in [-1.0, 1.0]:
			var lot := centre + Vector3(x * 11.0, 0, z * 11.0)
			var kind := _random.randf()
			if kind < 0.86:
				_building(lot, Vector2(x, z))
			else:
				_yard(lot, Vector2(x, z))
	for side in 4:
		var turn := side * PI / 2
		for along in [-10.0, 10.0]:
			_street_lamp(centre + Vector3(along, 0, 23.0).rotated(Vector3.UP, turn), turn)
		_alley_mouth(centre, turn)
		_furniture(centre, turn)
	if _random.randf() < 0.6:
		var turn := _random.randi() % 4 * PI / 2
		_hydrant(centre + Vector3(4.5, 0, 22.4).rotated(Vector3.UP, turn))


## Benches, bins, phones and boxes along the pavement.
func _furniture(centre: Vector3, turn: float) -> void:
	for x: float in [-16.0, -5.5, 5.5, 16.0]:
		var pick := _random.randf()
		var at := centre + Vector3(x + _random.randf_range(-1, 1), 0, 23.1).rotated(Vector3.UP, turn)
		if pick < 0.16:
			_put("bench", at, turn + PI)
			_wall(at + Vector3(0, 0.4, 0), Vector3(1.2, 0.8, 0.5), turn)
			seats.append({"position": at - Vector3(0, 0.02, 0.05).rotated(Vector3.UP, turn), "turn": turn})
		elif pick < 0.34:
			_put("bin", at, turn)
			_wall(at + Vector3(0, 0.45, 0), Vector3(0.6, 0.9, 0.55), turn)
		elif pick < 0.44:
			_put("utility", at, turn + PI)
			_wall(at + Vector3(0, 0.55, 0), Vector3(0.55, 1.1, 0.45), turn)
		elif pick < 0.50:
			_on("steel").tube(at, at + Vector3(0, 2.1, 0), 0.05, Color(0.3, 0.3, 0.32), 8)
			_on("steel").box(at + Vector3(0, 2.12, 0), Vector3(0.7, 0.05, 0.6), Color(0.25, 0.25, 0.27), turn)
			_put("payphone", at + Vector3(0, 1.05, -0.1).rotated(Vector3.UP, turn), turn + PI)
			_wall(at + Vector3(0, 1.0, 0), Vector3(0.4, 2.0, 0.4), turn)
		elif pick < 0.56:
			for i in 2:
				_put("barrier", at + Vector3(i * 1.6 - 0.8, 0, 1.6).rotated(Vector3.UP, turn), turn)
			_wall(at + Vector3(0, 0.4, 1.6).rotated(Vector3.UP, turn), Vector3(3.2, 0.8, 0.6), turn)


## Stands a scanned model somewhere. The same model is only kept in memory once.
func _put(name: String, at: Vector3, turn := 0.0, size := 1.0, dark := false, reach := 0.0) -> void:
	if not _props.has(name):
		var model: Node = load("res://assets/props/%s.glb" % name).instantiate()
		var part: MeshInstance3D = model.find_children("*", "MeshInstance3D", true, false)[0]
		_props[name] = {"mesh": part.mesh, "places": []}
		model.free()
	_props[name]["places"].append([Transform3D(Basis(Vector3.UP, turn).scaled(Vector3.ONE * size), at), dark, reach])


func _building(lot: Vector3, corner: Vector2) -> void:
	var floors := _random.randi_range(3, 7) + (_random.randi_range(2, 7) if _random.randf() < 0.3 else 0)
	var style := [0, 0, 0, 1, 2, 3][_random.randi() % 6] if floors < 9 else [1, 3, 3][_random.randi() % 3] as int
	var wide := 18.0
	var tall := GROUND + floors * FLOOR
	var seed_value := _random.randi() % 250 + 2
	var stone := Color(0.85, 0.83, 0.78) * _random.randf_range(0.55, 0.95)
	var kind: String = FIRST[rooms.size()] if rooms.size() < FIRST.size() else MIX[rooms.size() % MIX.size()]
	var names: Array = Inside.KINDS[kind]
	var name: String = names[_used.get(kind, 0) % names.size()]
	_used[kind] = int(_used.get(kind, 0)) + 1
	var base := GROUND
	for side in 4:
		var out := Vector3(0, 0, 1).rotated(Vector3.UP, side * PI / 2)
		var right := Vector3.UP.cross(out)
		var street := out.x * corner.x + out.z * corner.y > 0.5
		var color := Color(style / 8.0, seed_value / 255.0, wide / 64.0, 1.0 if street else 0.0)
		_on("facade").quad(lot + out * wide * 0.5 - right * wide * 0.5 + Vector3(0, base, 0), right * wide, Vector3.UP * (tall - base), color, Rect2(0, base, wide, tall - base))
		if street:
			_front(lot + out * wide * 0.5, right, out, style, stone, tall, kind, name)
		else:
			_back(lot + out * wide * 0.5, right, out, tall, style)
	# Cornice, parapet and roof.
	_on("stone").box(lot + Vector3(0, tall + 0.10, 0), Vector3(wide + 0.9, 0.34, wide + 0.9), stone)
	_on("stone").box(lot + Vector3(0, tall - 0.22, 0), Vector3(wide + 0.45, 0.30, wide + 0.45), stone * 0.9)
	for side in 4:
		var out := Vector3(0, 0, 1).rotated(Vector3.UP, side * PI / 2)
		_on("stone").box(lot + out * (wide * 0.5 - 0.1) + Vector3(0, tall + 0.65, 0), Vector3(wide, 0.8, 0.3), stone * 0.8, side * PI / 2)
	_roof(lot + Vector3(0, tall + 0.27, 0))
	_occluder(lot, wide, Inside.HEIGHT + 0.2, tall)
	var inside := Inside.new(self, _random)
	inside.room = rooms.size()
	inside.build(lot, corner, kind, name, stone, Color(style / 8.0, seed_value / 255.0, wide / 64.0, 0.0), tall)
	rooms.append({"centre": lot, "corner": corner, "kind": kind, "name": name, "lit": inside.lit > 0.5, "door": lot + Vector3(0, 0, corner.y * 10.6)})


## What stands behind a building need not be drawn.
func _occluder(lot: Vector3, wide: float, from: float, to: float) -> void:
	var box := BoxOccluder3D.new()
	box.size = Vector3(wide - 0.4, to - from - 0.2, wide - 0.4)
	var node := OccluderInstance3D.new()
	node.occluder = box
	node.position = lot + Vector3(0, (from + to) * 0.5, 0)
	add_child(node)


func _front(at: Vector3, right: Vector3, out: Vector3, style: int, stone: Color, tall: float, kind: String, name: String) -> void:
	var turn := atan2(out.x, out.z)
	_on("stone").box(at + out * 0.14 + Vector3(0, GROUND - 0.22, 0), Vector3(18.3, 0.42, 0.42), stone, turn)
	if style < 2:
		for i in 5:
			if kind == "garage" and i == 2:
				continue
			_on("stone").box(at + right * (-9.0 + i * 4.5) + out * 0.04 + Vector3(0, GROUND * 0.5, 0), Vector3(0.42, GROUND, 0.26), stone * 0.85, turn)
		for level in range(3, int((tall - GROUND) / FLOOR), 3):
			_on("stone").box(at + out * 0.05 + Vector3(0, GROUND + level * FLOOR + 0.1, 0), Vector3(18.1, 0.2, 0.24), stone * 0.9, turn)
	if _random.randf() < 0.45 and kind in ["shop", "diner"]:
		var slot := _random.randi() % 4
		var cloth := Color(NEON[_random.randi() % NEON.size()]).darkened(0.65).lerp(Color(0.08, 0.075, 0.07), 0.78)
		var middle := at + right * (-6.75 + slot * 4.5) + out * 0.75 + Vector3(0, 3.05, 0)
		var shade := _on("paint")
		shade.quad(middle - right * 2.0 + out * 0.6 - Vector3(0, 0.25, 0), right * 4.0, Vector3(0, 0.55, 0) - out * 1.3, cloth)
		shade.quad(middle + right * 2.0 + out * 0.6 - Vector3(0, 0.25, 0), -right * 4.0, Vector3(0, 0.55, 0) - out * 1.3, cloth * 0.5)
		shade.quad(middle - right * 2.0 + out * 0.6 - Vector3(0, 0.50, 0), right * 4.0, Vector3(0, 0.25, 0), cloth * 1.2)
	if name != "":
		_neon(at, right, out, name)


func _neon(at: Vector3, right: Vector3, out: Vector3, words: String) -> void:
	var color := Color(NEON[_random.randi() % NEON.size()])
	var text := Label3D.new()
	text.font = preload("res://assets/ui/barlow.woff2")
	text.font_size = 96
	text.outline_size = 0
	text.pixel_size = 0.0062
	text.shaded = false
	text.modulate = Color(color.r, color.g, color.b) * 1.3 + Color(0.25, 0.25, 0.25, 0)
	text.modulate.a = 1.0
	text.visibility_range_end = 75.0
	text.add_to_group("neon")
	var place := at + right * _random.randf_range(-5.0, 5.0)
	if _random.randf() < 0.5:
		# A blade sign standing out from the wall.
		text.text = "\n".join(words.replace(" ", "").split(""))
		text.line_spacing = -34.0
		var high := words.replace(" ", "").length() * 0.52 + 0.5
		place += out * 0.85 + Vector3(0, GROUND + 0.4 + high * 0.5, 0)
		_on("paint").box(place, Vector3(0.18, high, 0.95), Color(0.03, 0.03, 0.035), atan2(out.x, out.z))
		for way in [-1.0, 1.0]:
			var copy: Label3D = text if way < 0 else text.duplicate()
			copy.position = place + right * way * 0.11
			copy.rotation.y = atan2(right.x * way, right.z * way)
			copy.add_to_group("neon")
			add_child(copy)
	else:
		text.text = words
		place += out * 0.30 + Vector3(0, 3.62, 0)
		text.position = place + out * 0.08
		text.rotation.y = atan2(out.x, out.z)
		add_child(text)
		_on("paint").box(place, Vector3(words.length() * 0.36 + 0.4, 0.72, 0.12), Color(0.03, 0.03, 0.035), atan2(out.x, out.z))
	_signs.append({"at": place + out * 1.1, "color": color})


func _back(at: Vector3, right: Vector3, out: Vector3, tall: float, style: int) -> void:
	var turn := atan2(out.x, out.z)
	var dark := Color(0.30, 0.30, 0.31)
	for i in 3:
		var x := _random.randf_range(1.6, 8.0) * (1.0 if _random.randf() < 0.5 else -1.0)
		_on("steel").tube(at + right * x + out * 0.12, at + right * x + out * 0.12 + Vector3(0, tall, 0), 0.055, dark)
	for i in _random.randi_range(1, 4):
		var level := _random.randi_range(1, maxi(1, int((tall - GROUND) / FLOOR) - 1))
		var place := at + right * (_random.randi_range(-2, 2) * 3.0) + out * 0.32 + Vector3(0, GROUND + level * FLOOR + 0.45, 0)
		_put("aircon", place - Vector3(0, 0.45, 0), turn)
	if style < 2 and _random.randf() < 0.75:
		var iron := _on("steel")
		var x := _random.randf_range(-4.5, 4.5)
		for level in range(0, int((tall - GROUND) / FLOOR)):
			var y := GROUND + level * FLOOR + 0.15
			var deck := at + right * x + out * 0.75 + Vector3(0, y, 0)
			iron.box(deck, Vector3(4.6, 0.05, 1.25), dark * 0.8, turn)
			for rail in [0.5, 1.0]:
				iron.box(deck + out * 0.6 + Vector3(0, rail, 0), Vector3(4.6, 0.04, 0.04), dark, turn)
			for post in 6:
				iron.box(deck + out * 0.6 + right * (-2.28 + post * 0.912) + Vector3(0, 0.5, 0), Vector3(0.03, 1.0, 0.03), dark, turn)
			if (level + 1) * FLOOR + GROUND < tall - 1.0:
				var way := 1.0 if level % 2 == 0 else -1.0
				for step in 9:
					var t := step / 9.0
					iron.box(deck + right * way * (-1.7 + t * 3.2) + out * 0.28 + Vector3(0, t * FLOOR, 0), Vector3(0.30, 0.04, 0.55), dark, turn)
	# A dim lamp over the back door.
	if _random.randf() < 0.4:
		var bulb := at + right * _random.randf_range(-6, 6) + out * 0.18 + Vector3(0, 2.75, 0)
		_on("lamp_warm").box(bulb, Vector3(0.16, 0.12, 0.2), Color.WHITE, turn)
		_signs.append({"at": bulb + out * 0.6, "color": Color("ff9c48")})


func _roof(at: Vector3) -> void:
	_on("stone").box(at + Vector3(0, 0.02, 0), Vector3(17.6, 0.05, 17.6), Color(0.35, 0.35, 0.36))
	_on("stone").box(at + Vector3(_random.randf_range(-5, 5), 1.3, _random.randf_range(-5, 5)), Vector3(3.2, 2.6, 3.6), Color(0.6, 0.58, 0.55))
	for i in 3:
		_on("steel").box(at + Vector3(_random.randf_range(-7, 7), 0.6, _random.randf_range(-7, 7)), Vector3(1.6, 1.2, 1.3), Color(0.5, 0.5, 0.5))
	if _random.randf() < 0.35:
		var tank := at + Vector3(_random.randf_range(-5, 5), 0, _random.randf_range(-5, 5))
		for leg in 4:
			var foot := Vector3(1.0 if leg % 2 else -1.0, 0, 1.0 if leg > 1 else -1.0)
			_on("steel").tube(tank + foot, tank + foot + Vector3(0, 2.2, 0), 0.07, Color(0.3, 0.3, 0.3), 5)
		_on("paint").tube(tank + Vector3(0, 2.2, 0), tank + Vector3(0, 5.0, 0), 1.5, Color(0.20, 0.13, 0.09), 14)
		_on("paint").tube(tank + Vector3(0, 5.0, 0), tank + Vector3(0, 6.0, 0), 1.65, Color(0.12, 0.10, 0.09), 14, 0.05)


## An open lot: fenced on the alley side, with containers or parked cars.
func _yard(lot: Vector3, corner: Vector2) -> void:
	var containers := _random.randf() < 0.5
	for i in 3:
		var at := lot + Vector3(-5.6 + i * 5.6, 0, -corner.y * _random.randf_range(1.0, 3.5))
		if containers:
			var color: Color = [Color(0.17, 0.075, 0.05), Color(0.06, 0.10, 0.14), Color(0.10, 0.13, 0.10), Color(0.16, 0.15, 0.13)][_random.randi() % 4]
			for level in 1 + _random.randi() % 2:
				var base := at + Vector3(0, 1.3 + level * 2.6, 0)
				_on("paint").box(base, Vector3(2.4, 2.55, 6.2), color)
				for rib in 20:
					for side in [-1.0, 1.0]:
						_on("paint").box(base + Vector3(side * 1.215, 0, -2.95 + rib * 0.31), Vector3(0.05, 2.3, 0.14), color * 0.9)
			_wall(at + Vector3(0, 2.6, 0), Vector3(2.45, 5.2, 6.25))
		elif _random.randf() < 0.8:
			_car(at, PI * (_random.randi() % 2) + _random.randf_range(-0.05, 0.05), "van" if _random.randf() < 0.25 else "car")
	starts.append(lot + Vector3(corner.x * 6.5, 0, corner.y * 6.5))
	var back := lot - Vector3(0, 0, corner.y * 8.9)
	_on("stone").box(back + Vector3(0, 1.2, 0), Vector3(17.8, 2.4, 0.25), Color(0.6, 0.58, 0.55))
	_wall(back + Vector3(0, 1.2, 0), Vector3(17.8, 2.4, 0.25))


func _alley_mouth(centre: Vector3, turn: float) -> void:
	var place := func(x: float, z: float) -> Vector3: return centre + Vector3(x, 0, z).rotated(Vector3.UP, turn)
	if _random.randf() < 0.55:
		var side := 1.0 if _random.randf() < 0.5 else -1.0
		var at: Vector3 = place.call(side * 1.38, _random.randf_range(13.4, 17.0))
		_dumpster(at, turn - side * PI / 2)
	for i in _random.randi_range(2, 6):
		var side := 1.0 if _random.randf() < 0.5 else -1.0
		var at: Vector3 = place.call(side * _random.randf_range(1.55, 1.8), [4.0, 6.5, 8.5, 14.0, 16.5, 18.5][_random.randi() % 6] + _random.randf_range(-0.5, 0.5))
		_put("trashbag" if _random.randf() < 0.7 else "cardboard", at, _random.randf() * TAU, _random.randf_range(0.85, 1.2))
	if _random.randf() < 0.4:
		var at: Vector3 = place.call(-1.45, 5.0)
		for level in 3:
			_put("crate", at + Vector3(0, level * 0.35, 0), turn + level * 0.15)
		_wall(at + Vector3(0, 0.6, 0), Vector3(0.85, 1.2, 0.5), turn)
	if _random.randf() < 0.5:
		var at: Vector3 = place.call(1.5, 11.5)
		_put(["barrel", "bin", "tyre"][_random.randi() % 3], at, _random.randf() * TAU)
	if _random.randf() < 0.30:
		_first_aid(place.call(-1.93, 16.5), turn + PI / 2)


func _dumpster(at: Vector3, turn: float) -> void:
	var node: Node3D = load("res://assets/street/dumpster.glb").instantiate()
	Surfaces.dress(node)
	node.position = at
	node.rotation.y = turn
	_reach(node, 70.0)
	add_child(node)
	_wall(at + Vector3(0, 0.62, 0), Vector3(1.95, 1.25, 1.15), turn)
	var front := at + Vector3(0, 0, 1.15).rotated(Vector3.UP, turn)
	hides.append({"position": at, "front": front, "kind": "dumpster"})


func _first_aid(at: Vector3, turn: float) -> void:
	var node := Node3D.new()
	node.position = at + Vector3(0, 1.35, 0)
	node.rotation.y = turn
	add_child(node)
	for part in [["paint", Vector3(0.46, 0.46, 0.18), Vector3.ZERO, Color(0.75, 0.75, 0.75)], ["medical", Vector3(0.28, 0.085, 0.02), Vector3(0, 0, 0.095), Color.WHITE], ["medical", Vector3(0.085, 0.28, 0.02), Vector3(0, 0, 0.095), Color.WHITE]]:
		var builder := Builder.new()
		builder.box(part[2], part[1], part[3])
		node.add_child(_mesh(builder, part[0]))
	medkits.append({"position": at + Vector3(0, 0, 0.6).rotated(Vector3.UP, turn), "node": node, "used": false})


## Something worth picking up, lying where someone left it.
func lay(id: String, at: Vector3, turn: float, room := -1) -> void:
	var node := Node3D.new()
	node.position = at
	node.rotation.y = turn
	var model := Body.prop(id)
	if id != "ammo":
		model.rotation = Vector3(0, 0, PI / 2)  # on its side
		model.position.y = 0.05
	node.add_child(model)
	_reach(node, 24.0)
	add_child(node)
	loot.append({"position": at, "id": id, "node": node, "taken": false, "room": room})


func _street_lamp(at: Vector3, turn: float) -> void:
	var out := Vector3(0, 0, 1).rotated(Vector3.UP, turn)
	var pole := _on("steel")
	var dark := Color(0.16, 0.17, 0.18)
	pole.tube(at, at + Vector3(0, 0.9, 0), 0.13, dark, 10, 0.09)
	pole.tube(at + Vector3(0, 0.9, 0), at + Vector3(0, 6.3, 0), 0.075, dark, 8, 0.05)
	pole.tube(at + Vector3(0, 6.3, 0), at + out * 1.45 + Vector3(0, 6.62, 0), 0.045, dark, 6)
	pole.box(at + out * 1.45 + Vector3(0, 6.60, 0), Vector3(0.30, 0.13, 0.75), dark, turn)
	var bulb := at + out * 1.4
	# The same sum the shader uses, so the glass matches the light it throws.
	var tone := _lamp_tone(Vector2(bulb.x, bulb.z))
	if tone <= 0.93:
		_on("lamp_warm" if tone < 0.62 else "lamp_cold").box(bulb + Vector3(0, 6.52, 0), Vector3(0.24, 0.03, 0.6), Color.WHITE, turn)
		_lamps.append(Vector3(bulb.x, 6.2 if tone < 0.62 else 6.21, bulb.z))
	_wall(at + Vector3(0, 1.5, 0), Vector3(0.2, 3.0, 0.2))


func _lamp_tone(at: Vector2) -> float:
	var p := (Vector2(floorf(at.x + 0.001), floorf(at.y + 0.001)) + Vector2(71, 71)) * Vector2(0.1031, 0.1130)
	p = Vector2(fposmod(p.x, 1.0), fposmod(p.y, 1.0))
	p += Vector2.ONE * p.dot(Vector2(p.y, p.x) + Vector2(33.33, 33.33))
	return fposmod((p.x + p.y) * p.x * 97.31, 1.0)


func _hydrant(at: Vector3) -> void:
	_put("hydrant", at, _random.randf() * TAU)
	_wall(at + Vector3(0, 0.4, 0), Vector3(0.3, 0.8, 0.3))


## The zone ends at a concrete wall with wire and red lamps; the city goes on behind it.
func _border() -> void:
	for side in 4:
		_chunk = "edge%d" % side
		var turn := side * PI / 2
		var out := Vector3(0, 0, 1).rotated(Vector3.UP, turn)
		var right := Vector3.UP.cross(out)
		_on("ground").quad(out * HALF + right * (HALF + 28), right * -(HALF * 2 + 56), out * 28.0, Color.WHITE)
		for i in 34:
			var at := out * (LIMIT + 0.4) + right * (-LIMIT + 1.9 + i * 7.08)
			_on("stone").box(at + Vector3(0, 1.6, 0), Vector3(7.0, 3.2, 0.35), Color(0.72, 0.70, 0.66), turn)
			_on("steel").tube(at + right * 3.5 + Vector3(0, 3.2, 0), at + right * 3.5 + Vector3(0, 4.1, 0) - out * 0.35, 0.035, Color(0.3, 0.3, 0.3), 5)
			for wire in 3:
				var y := Vector3(0, 3.45 + wire * 0.28, 0) - out * (0.1 + wire * 0.11)
				_on("steel").box(at + y, Vector3(7.08, 0.02, 0.02), Color(0.4, 0.4, 0.4), turn)
			if i % 3 == 1:
				_on("alarm").box(at - out * 0.22 + Vector3(0, 2.9, 0), Vector3(0.30, 0.12, 0.08), Color.WHITE, turn)
		_wall(out * (LIMIT + 0.4) + Vector3(0, 5, 0), Vector3(LIMIT * 2 + 4, 10, 0.4), turn)
		for i in 12:
			var tall := GROUND + _random.randi_range(5, 15) * FLOOR
			var at := out * (HALF + 24.0 + _random.randf_range(0, 4)) + right * (-HALF - 10 + i * 21.5)
			var color := Color([1, 3, 0][_random.randi() % 3] / 8.0, _random.randf(), 20.0 / 64.0, 0.0)
			_on("facade").quad(at + out * -10.0 + right * 10.0, right * -20.0, Vector3.UP * tall, color, Rect2(0, 0, 20, tall))
			_on("facade").quad(at + out * 10.0 + right * 10.0, out * -20.0, Vector3.UP * tall, color, Rect2(0, 0, 20, tall))
			_on("facade").quad(at + out * -10.0 - right * 10.0, out * 20.0, Vector3.UP * tall, color, Rect2(0, 0, 20, tall))
			_on("stone").box(at + Vector3(0, tall + 0.2, 0), Vector3(20.6, 0.6, 20.6), Color(0.5, 0.5, 0.5), turn)


# --- Cars ---------------------------------------------------------------------------------

func _park_cars() -> void:
	for line in BLOCKS + 1:
		for part in BLOCKS:
			for turn in [0.0, PI / 2]:
				for side in [-1.0, 1.0]:
					var middle := (part + 0.5) * PITCH - HALF
					for slot in [-14.5, -5.2, 0.6, 6.4, 14.8]:
						if _random.randf() < 0.30:
							var at := Vector3(line * PITCH - HALF + side * 3.35, 0, middle + slot + _random.randf_range(-0.4, 0.4))
							if turn > 0.0:
								at = Vector3(at.z, 0, at.x)
							if at.distance_to(Vector3(3.35, 0, 20.0)) < 8.0:
								continue  # where the title picture is taken
							var van := _random.randf() < 0.18
							_car(at, turn + (0.0 if side > 0 else PI) + _random.randf_range(-0.03, 0.03), "van" if van else "car")


func _car(at: Vector3, turn: float, kind: String) -> void:
	var color := "car%d" % (_random.randi() % Surfaces.CAR_COLORS.size())
	if not _cars.has(kind):
		var model: Node = load("res://assets/street/%s.glb" % kind).instantiate()
		_cars[kind] = {"mesh": model.find_children("*", "MeshInstance3D", true, false)[0].mesh, "places": {}}
		model.free()
	var places: Dictionary = _cars[kind]["places"]
	var chunk := "%s@%d/%d" % [color, floori((at.x + HALF) / PITCH), floori((at.z + HALF) / PITCH)]
	if not places.has(chunk):
		places[chunk] = []
	places[chunk].append(Transform3D(Basis(Vector3.UP, turn), at))
	var size := Vector3(1.85, 1.35, 4.5) if kind == "car" else Vector3(2.0, 2.1, 5.2)
	_wall(at + Vector3(0, size.y * 0.5, 0), size, turn)
	if kind == "van" and hides.size() < 60:
		hides.append({"position": at, "front": at + Vector3(0, 0, -3.3).rotated(Vector3.UP, turn), "kind": "van"})


# --- Turning it all into meshes -----------------------------------------------------------

func _mesh(builder: Builder, material: String) -> MeshInstance3D:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = builder.points
	arrays[Mesh.ARRAY_NORMAL] = builder.normals
	arrays[Mesh.ARRAY_TEX_UV] = builder.uvs
	arrays[Mesh.ARRAY_COLOR] = builder.colors
	arrays[Mesh.ARRAY_INDEX] = builder.index
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = Surfaces.material(material)
	return node


func _flush() -> void:
	for key: String in _builders:
		var material := key.get_slice(":", 1)
		var node := _mesh(_builders[key], material)
		if material in ["ground", "alarm", "lamp_warm", "lamp_cold", "rubber", "pane", "tube", "cooler"] or material.begins_with("indoor"):
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if material in ["indoor_item", "tube", "cooler"]:
			node.visibility_range_end = 85.0
		add_child(node)
	_builders.clear()
	# Cars are detailed; their shadows are plain boxes, which nobody notices and phones like.
	var shadows := Builder.new()
	for kind: String in _cars:
		var mesh: Mesh = _cars[kind]["mesh"]
		for chunk: String in _cars[kind]["places"]:
			for place: Transform3D in _cars[kind]["places"][chunk]:
				var node := MeshInstance3D.new()
				node.mesh = mesh
				node.transform = place
				for i in mesh.get_surface_count():
					var name := mesh.surface_get_material(i).resource_name
					node.set_surface_override_material(i, Surfaces.material(chunk.get_slice("@", 0) if name == "paint" else name))
				node.visibility_range_end = 95.0
				node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				add_child(node)
				var turn := place.basis.get_euler().y
				if kind == "car":
					shadows.box(place * Vector3(0, 0.62, 0), Vector3(1.62, 0.55, 4.1), Color.WHITE, turn)
					shadows.box(place * Vector3(0, 1.10, 0.2), Vector3(1.25, 0.45, 2.0), Color.WHITE, turn)
				else:
					shadows.box(place * Vector3(0, 1.15, 0), Vector3(1.75, 1.6, 4.8), Color.WHITE, turn)
	for name: String in _props:
		var mesh: Mesh = _props[name]["mesh"]
		var long := mesh.get_aabb().size.length()
		for place: Array in _props[name]["places"]:
			var node := MeshInstance3D.new()
			node.mesh = mesh
			node.transform = place[0]
			for i in mesh.get_surface_count():
				var material := mesh.surface_get_material(i).resource_name
				node.set_surface_override_material(i, Surfaces.material(material + (":dark" if place[1] and material.begins_with("prop_") else "")))
			# Small things vanish before anyone could make them out.
			node.visibility_range_end = place[2] if place[2] > 0.0 else clampf(long * 22.0, 16.0, 42.0)
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.lod_bias = 0.7
			add_child(node)
	var shade := _mesh(shadows, "rubber")
	shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	add_child(shade)
	_cars.clear()
	_props.clear()


func _reach(root: Node, meters: float) -> void:
	for node in root.find_children("*", "MeshInstance3D", true, false):
		node.visibility_range_end = meters


# --- Lights for people: the city's own shaders light everything else -------------------------

func _lights() -> void:
	for i in NEAR_LIGHTS * 2:
		var light := OmniLight3D.new()
		light.omni_range = 13.0 if i < NEAR_LIGHTS else 7.0
		light.omni_attenuation = 1.1
		light.light_energy = 0.0
		light.light_specular = 0.6
		light.light_cull_mask = 2 if i < NEAR_LIGHTS else 3
		add_child(light)
		(_lamp_pool if i < NEAR_LIGHTS else _sign_pool).append(light)


## Everything that runs on electricity: signs, tubes and lamps.
func _switch() -> void:
	RenderingServer.global_shader_parameter_set("grid_on", power)
	for sign in get_tree().get_nodes_in_group("neon"):
		sign.visible = power > 0.3
	for name: String in GLOWS:
		(Surfaces.material(name) as StandardMaterial3D).emission_energy_multiplier = GLOWS[name] * power


func update(delta: float, lamp_power: float) -> void:
	if watcher == null:
		return
	if absf(_power_shown - power) > 0.01 or power > 0.0 and power < 1.0:
		_power_shown = power
		_switch()
	lamp_power *= power
	var here := watcher.global_position
	_share(_lamps, _lamp_pool, here, func(at: Vector3) -> Vector3: return at, func(at: Vector3) -> Color: return Color("ffa35c") if at.y < 6.205 else Color("c4d8ff"), 5.0 * lamp_power, delta)
	_share(_signs, _sign_pool, here, func(s: Dictionary) -> Vector3: return s["at"], func(s: Dictionary) -> Color: return s["color"], 1.6 * lamp_power, delta)


## The nearest lamps borrow the few real lights. Fading hides the hand-over.
func _share(all: Array, pool: Array[OmniLight3D], here: Vector3, place: Callable, tint: Callable, energy: float, delta: float) -> void:
	var near: Array = []
	for one: Variant in all:
		var distance: float = here.distance_squared_to(place.call(one))
		if distance < 900.0:
			near.append([distance, one])
	near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	near.resize(mini(near.size(), pool.size()))
	var free: Array = near.duplicate()
	var idle: Array[OmniLight3D] = []
	for light in pool:
		var kept := false
		for entry: Array in near:
			if light.position.is_equal_approx(place.call(entry[1])):
				free.erase(entry)
				kept = true
		light.light_energy = move_toward(light.light_energy, energy if kept else 0.0, delta * 9.0)
		if not kept and light.light_energy <= 0.01:
			idle.append(light)
	for light in idle:
		if free.is_empty():
			return
		var entry: Array = free.pop_front()
		light.position = place.call(entry[1])
		light.light_color = tint.call(entry[1])


# --- Finding a way ---------------------------------------------------------------------------

func _cell(at: Vector3) -> Vector2i:
	var cell := Vector2i(roundi(at.x), roundi(at.z)).clamp(grid.region.position, grid.region.end - Vector2i.ONE)
	if not grid.is_point_solid(cell):
		return cell
	for ring in range(1, 12):
		var best := cell
		var closest := INF
		for x in range(-ring, ring + 1):
			for y in range(-ring, ring + 1):
				var other := cell + Vector2i(x, y)
				if maxi(absi(x), absi(y)) == ring and grid.region.has_point(other) and not grid.is_point_solid(other):
					var gap := Vector2(other).distance_squared_to(Vector2(at.x, at.z))
					if gap < closest:
						closest = gap
						best = other
		if closest < INF:
			return best
	return cell


func path(from: Vector3, to: Vector3) -> PackedVector3Array:
	var result := PackedVector3Array()
	for cell in grid.get_id_path(_cell(from), _cell(to), true):
		result.append(Vector3(cell.x, 0, cell.y))
	return result


## Whether a body could walk straight from one point to the other.
func clear_walk(from: Vector3, to: Vector3) -> bool:
	var steps := ceili(from.distance_to(to) / 0.5)
	for i in steps + 1:
		var at := from.lerp(to, float(i) / maxi(1, steps))
		if grid.is_point_solid(Vector2i(roundi(at.x), roundi(at.z)).clamp(grid.region.position, grid.region.end - Vector2i.ONE)):
			return false
	return true


func open_place(at: Vector3) -> Vector3:
	var cell := _cell(at)
	return Vector3(cell.x, 0, cell.y)


## A random street corner at least `far` metres from `from`.
func away_from(from: Vector3, far: float, random: RandomNumberGenerator) -> Vector3:
	var best := Vector3.ZERO
	for i in 24:
		var at := Vector3(random.randi_range(0, BLOCKS), 0, random.randi_range(0, BLOCKS)) * PITCH - Vector3(HALF, 0, HALF)
		if at.distance_to(from) > best.distance_to(from):
			best = at
		if at.distance_to(from) > far and random.randf() < 0.5:
			best = at
			break
	return open_place(best)


## The building someone is inside, or an empty dictionary.
func room_at(at: Vector3) -> Dictionary:
	for room in rooms:
		if absf(at.x - room["centre"].x) < 9.0 and absf(at.z - room["centre"].z) < 9.0:
			return room
	return {}


## The rooms of a kind, nearest first.
func rooms_of(kind: String, from: Vector3) -> Array:
	var found := rooms.filter(func(r: Dictionary) -> bool: return r["kind"] == kind or r["name"] == kind)
	found.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["centre"].distance_squared_to(from) < b["centre"].distance_squared_to(from))
	return found


## 0 in a black alley, 1 under a street lamp.
func brightness(at: Vector3) -> float:
	if power < 0.5:
		return 0.3
	var room := room_at(at)
	if not room.is_empty():
		return 0.85 if room["lit"] else 0.1
	var inside := FRONT - maxf(absf(fposmod(at.x + HALF, PITCH) - PITCH / 2), absf(fposmod(at.z + HALF, PITCH) - PITCH / 2))
	return 1.0 - smoothstep(0.0, 5.0, inside)
