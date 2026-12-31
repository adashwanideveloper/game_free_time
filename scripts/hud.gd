## Everything drawn over the game: the clock, the task, the map, the weapon and the warnings.
extends Control

const FONT := preload("res://assets/ui/barlow.woff2")
const Story := preload("res://scripts/story.gd")
const Creature := preload("res://scripts/creature.gd")
const City := preload("res://scripts/city.gd")
const PAPER := Color("eef1f5")
const HOT := Color("ff4632")
const SAFE := Color("8fe0b0")
const GOLD := Color("f0c878")
const COLD := Color("bcd6ff")
const MAP := 82.0  ## radius on screen
const MAP_REACH := 58.0  ## metres shown

var story: Story
var player: Node3D
var foes: Array = []
var crowd: Node
var goal := Vector3.INF
var dread := 0.0  ## how near the worst of them is
var city: Node3D
var camera_yaw := 0.0
var _message := ""
var _message_left := 0.0
var _banner := ""
var _under := ""
var _banner_left := 0.0
var _banner_tint := HOT
var _task := ""
var _task_new := 0.0
var _told := ""
var _told_left := 0.0
var _hurt := 0.0
var _hurt_from := Vector3.ZERO
var _bump := 0.0
var _clock := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func reset() -> void:
	_message_left = 0.0
	_banner_left = 0.0
	_told_left = 0.0
	_hurt = 0.0


func say(text: String, seconds := 3.5) -> void:
	_message = text
	_message_left = seconds


## A line of the story, at the bottom like a film.
func tell(text: String) -> void:
	_told = text
	_told_left = 3.0 + text.length() * 0.06


func task(text: String) -> void:
	_task = text
	_task_new = 1.0


func banner(title: String, under: String, tint := HOT, seconds := 3.4) -> void:
	_banner = title
	_under = under
	_banner_tint = tint
	_banner_left = seconds


func hurt(from: Vector3) -> void:
	_hurt = 1.0
	_hurt_from = from


func bump() -> void:
	_bump = 1.0


func _process(delta: float) -> void:
	_clock += delta
	_message_left -= delta
	_banner_left -= delta
	_told_left -= delta
	_task_new = maxf(0.0, _task_new - delta * 0.25)
	_hurt = maxf(0.0, _hurt - delta * 1.3)
	_bump = maxf(0.0, _bump - delta * 5.0)
	if visible:
		queue_redraw()


func _text(at: Vector2, text: String, font_size: int, color := PAPER, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0) -> void:
	draw_string_outline(FONT, at, text, align, width, font_size, 6, Color(0, 0, 0, 0.55 * color.a))
	draw_string(FONT, at, text, align, width, font_size, color)


func _draw() -> void:
	if story == null or player == null or story.stages.is_empty():
		return
	_draw_edges()
	_draw_goal()
	_draw_clock()
	_draw_map()
	_draw_body()
	_draw_weapon()
	_draw_senses()
	_draw_boss()
	var mid := size.x * 0.5
	if _banner_left > 0.0:
		var alpha := clampf(_banner_left, 0.0, 1.0)
		var y := size.y * 0.30
		draw_rect(Rect2(0, y - 52, size.x, 96), Color(0, 0, 0, 0.45 * alpha))
		draw_rect(Rect2(0, y - 52, size.x, 2), Color(_banner_tint, alpha * 0.8))
		draw_rect(Rect2(0, y + 42, size.x, 2), Color(_banner_tint, alpha * 0.8))
		_text(Vector2(0, y + 2), _banner, 46, Color(_banner_tint, alpha), HORIZONTAL_ALIGNMENT_CENTER, size.x)
		_text(Vector2(0, y + 31), _under, 21, Color(PAPER, alpha), HORIZONTAL_ALIGNMENT_CENTER, size.x)
	if _message_left > 0.0:
		_text(Vector2(mid - 420, 152), _message, 23, Color(PAPER, clampf(_message_left * 2.0, 0.0, 1.0)), HORIZONTAL_ALIGNMENT_CENTER, 840)
	if _told_left > 0.0:
		var alpha := clampf(_told_left, 0.0, 1.0)
		var wide := minf(860.0, size.x - 860.0)
		draw_multiline_string_outline(FONT, Vector2(mid - wide * 0.5, size.y - 92), _told, HORIZONTAL_ALIGNMENT_CENTER, wide, 24, 3, 7, Color(0, 0, 0, 0.8 * alpha))
		draw_multiline_string(FONT, Vector2(mid - wide * 0.5, size.y - 92), _told, HORIZONTAL_ALIGNMENT_CENTER, wide, 24, 3, Color(GOLD.lerp(PAPER, 0.5), alpha))
	if player.is_raised() or player.arms.kind() == "throw":
		var c := size * 0.5
		draw_circle(c, 2.5, Color(PAPER, 0.95), true, -1.0, true)
		for way in [Vector2.RIGHT, Vector2.LEFT, Vector2.DOWN, Vector2.UP]:
			draw_line(c + way * 9.0, c + way * 17.0, Color(PAPER, 0.8), 2.0, true)
	if _bump > 0.0:
		var c := size * 0.5
		for way in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
			draw_line(c + way * 9.0, c + way * (18.0 + _bump * 5.0), Color(PAPER, _bump), 3.0, true)


func _draw_clock() -> void:
	var mid := size.x * 0.5
	var dead: bool = story.is_dead_hour()
	var tint := COLD if dead else PAPER
	var words := Story.clock_text(story.time_of_day() if story.running else 3.0)
	_text(Vector2(mid - 200, 48), words, 44, tint, HORIZONTAL_ALIGNMENT_CENTER, 400)
	var under := "NIGHT %d" % (story.night + 1)
	if dead:
		under = "THE DEAD HOUR"
	if story.running and story.stage()["do"] == "survive":
		under = "HOLD OUT  %d:%02d" % [int(story.seconds_left()) / 60, int(story.seconds_left()) % 60]
	_text(Vector2(mid - 200, 72), under, 18, Color(tint, 0.85), HORIZONTAL_ALIGNMENT_CENTER, 400)
	var high := int(26 + _task_new * 5)
	_text(Vector2(size.x - 700, 46), _task, high, GOLD.lerp(PAPER, 1.0 - _task_new), HORIZONTAL_ALIGNMENT_RIGHT, 600)
	if goal != Vector3.INF:
		_text(Vector2(size.x - 700, 72), "%d m" % int(player.global_position.distance_to(goal)), 18, Color(GOLD, 0.9), HORIZONTAL_ALIGNMENT_RIGHT, 600)


## A mark over the place the story wants, or at the edge of the screen when it is behind you.
func _draw_goal() -> void:
	var camera := get_viewport().get_camera_3d()
	if goal == Vector3.INF or camera == null:
		return
	var at := goal + Vector3(0, 0.55, 0)
	var inner := Rect2(Vector2(70, 130), size - Vector2(140, 300))
	var place := camera.unproject_position(at)
	if camera.is_position_behind(at):
		place = size - place
		place.y = inner.end.y
	place = place.clamp(inner.position, inner.end)
	var near := player.global_position.distance_to(goal) < 3.0
	var tall := 11.0 + 2.0 * sin(_clock * 4.0)
	draw_colored_polygon([place + Vector2(0, tall), place + Vector2(-8, 0), place + Vector2(0, -tall), place + Vector2(8, 0)], Color(GOLD, 0.35 if near else 0.95))
	draw_polyline([place + Vector2(0, tall), place + Vector2(-8, 0), place + Vector2(0, -tall), place + Vector2(8, 0), place + Vector2(0, tall)], Color(0, 0, 0, 0.6), 1.5, true)


func _draw_weapon() -> void:
	var arms: RefCounted = player.arms
	var at := Vector2(size.x - 660, size.y - 50)
	_text(at, arms.info()["name"], 21, PAPER, HORIZONTAL_ALIGNMENT_RIGHT, 190)
	if arms.is_ranged():
		var left := int(arms.loaded[arms.current])
		_text(at + Vector2(0, -26), "%d / %d" % [left, int(arms.spare[arms.current])], 30, HOT if left == 0 else PAPER, HORIZONTAL_ALIGNMENT_RIGHT, 190)


func _on_map(at: Vector3) -> Vector2:
	var to := at - player.global_position
	return Vector2(to.x, to.z).rotated(camera_yaw) / MAP_REACH * MAP


func _draw_map() -> void:
	var c := Vector2(110, 112)
	draw_circle(c, MAP + 3, Color(0.02, 0.025, 0.035, 0.72), true, -1.0, true)
	# Buildings: four to a block, clipped to the circle.
	var here := player.global_position
	for i in City.BLOCKS:
		for j in City.BLOCKS:
			for x in [-11.0, 11.0]:
				for z in [-11.0, 11.0]:
					var lot := Vector3((i + 0.5) * City.PITCH - City.HALF + x, 0, (j + 0.5) * City.PITCH - City.HALF + z)
					if absf(lot.x - here.x) > MAP_REACH + 14 or absf(lot.z - here.z) > MAP_REACH + 14:
						continue
					var shape := PackedVector2Array()
					for corner in [Vector3(-9, 0, -9), Vector3(9, 0, -9), Vector3(9, 0, 9), Vector3(-9, 0, 9)]:
						shape.append(_on_map(lot + corner))
					var open: bool = goal != Vector3.INF and absf(goal.x - lot.x) < 9.0 and absf(goal.z - lot.z) < 9.0
					for part in Geometry2D.intersect_polygons(shape, _circle()):
						for k in part.size():
							part[k] += c
						if part.size() > 2:
							draw_colored_polygon(part, Color(0.94, 0.78, 0.47, 0.75) if open else Color(0.36, 0.40, 0.47, 0.55))
	for spot: Dictionary in city.hides:
		var at := _on_map(spot["position"])
		if at.length() < MAP - 4:
			draw_rect(Rect2(c + at - Vector2(2.5, 2.5), Vector2(5, 5)), Color(0.55, 0.85, 1.0, 0.8))
	for kit: Dictionary in city.medkits:
		var at := _on_map(kit["position"])
		if not kit["used"] and at.length() < MAP - 5:
			draw_rect(Rect2(c + at - Vector2(4, 1.3), Vector2(8, 2.6)), SAFE)
			draw_rect(Rect2(c + at - Vector2(1.3, 4), Vector2(2.6, 8)), SAFE)
	for item: Dictionary in city.loot:
		var at := _on_map(item["position"])
		if not item["taken"] and item["node"].visible and at.length() < MAP - 5 and item["position"].distance_to(here) < 26.0:
			draw_circle(c + at, 3.5, GOLD, true, -1.0, true)
	if goal != Vector3.INF:
		var at := c + _on_map(goal).limit_length(MAP - 7)
		draw_colored_polygon([at + Vector2(0, 7), at + Vector2(-6, 0), at + Vector2(0, -7), at + Vector2(6, 0)], GOLD)
	for foe: Node3D in foes:
		if foe.is_active() and (foe.is_chasing() or foe.state == "shadow" or foe.global_position.distance_to(here) < 16.0):
			var at := _on_map(foe.global_position).limit_length(MAP - 5)
			draw_circle(c + at, 5.0 + 1.5 * sin(_clock * 9.0), COLD if foe is Creature else (Color("5a9cff") if foe.has_signal("arrested") else HOT), true, -1.0, true)
	draw_colored_polygon([c + Vector2(0, -8), c + Vector2(6, 6), c + Vector2(0, 3), c + Vector2(-6, 6)], PAPER)
	draw_arc(c, MAP + 2, 0, TAU, 72, Color(PAPER, 0.5), 2.0, true)
	var north := c + Vector2(0, -MAP - 2).rotated(camera_yaw)
	draw_circle(north, 9, Color(0.02, 0.025, 0.035, 0.9), true, -1.0, true)
	draw_string(FONT, north + Vector2(-9, 5), "N", HORIZONTAL_ALIGNMENT_CENTER, 18, 14, PAPER)


var _round := PackedVector2Array()


func _circle() -> PackedVector2Array:
	if _round.is_empty():
		for i in 40:
			_round.append(Vector2.from_angle(TAU * i / 40.0) * MAP)
	return _round


func _draw_body() -> void:
	var at := Vector2(212, 38)
	draw_rect(Rect2(at - Vector2(2, 2), Vector2(204, 14)), Color(0, 0, 0, 0.5))
	draw_rect(Rect2(at, Vector2(2.0 * player.health, 10)), HOT if player.health < 35.0 else PAPER)
	draw_rect(Rect2(at + Vector2(-2, 15), Vector2(154, 8)), Color(0, 0, 0, 0.5))
	draw_rect(Rect2(at + Vector2(0, 17), Vector2(1.5 * player.stamina, 4)), Color("ffc24a"))
	var state := ""
	if player.is_hidden():
		state = "HIDDEN"
	elif player.wanted > 0.0 and foes.any(func(f: Node) -> bool: return f.has_signal("arrested") and f.is_active()):
		state = "WANTED"
	elif foes.any(func(f: Node) -> bool: return f.is_active() and f.is_chasing()):
		state = "HUNTED"
	elif crowd.watching > 0 and foes.any(func(f: Node) -> bool: return f.state == "shadow"):
		state = "SAFE WHILE THEY WATCH: %d" % crowd.watching
	elif player.crouching:
		state = "SNEAKING"
	if state != "":
		_text(at + Vector2(0, 46), state, 18, {"HIDDEN": Color("8bd8ff"), "HUNTED": HOT, "WANTED": Color("5a9cff"), "SNEAKING": Color(PAPER, 0.8)}.get(state, SAFE))


func _draw_boss() -> void:
	for foe: Node3D in foes:
		if foe is Creature and foe.kind == "keeper" and foe.is_active() and foe.mortal:
			var wide := 460.0
			var at := Vector2((size.x - wide) * 0.5, 96)
			_text(at + Vector2(0, 14), "THE KEEPER", 20, COLD, HORIZONTAL_ALIGNMENT_CENTER, wide)
			draw_rect(Rect2(at + Vector2(-2, 20), Vector2(wide + 4, 10)), Color(0, 0, 0, 0.55))
			draw_rect(Rect2(at + Vector2(0, 22), Vector2(wide * foe.health / foe.full, 6)), HOT)


## A mark round the middle of the screen for every hunter who is starting to notice.
func _draw_senses() -> void:
	var c := size * 0.5
	for hunter: Node3D in foes:
		if not hunter.is_active() or hunter.awareness < 0.06:
			continue
		var to := hunter.global_position - player.global_position
		var angle := Vector2(to.x, to.z).rotated(camera_yaw).angle()
		var chasing: bool = hunter.is_chasing()
		var tint := HOT if chasing else Color("ffd76a").lerp(HOT, hunter.awareness)
		var reach := 150.0
		draw_arc(c, reach, angle - 0.16, angle + 0.16, 16, Color(0, 0, 0, 0.35), 9.0, true)
		draw_arc(c, reach, angle - 0.16 * hunter.awareness, angle + 0.16 * hunter.awareness, 16, Color(tint, 0.9), 5.0, true)
		if chasing:
			var tip := c + Vector2.from_angle(angle) * (reach + 16.0)
			var side := Vector2.from_angle(angle + PI / 2) * 8.0
			draw_colored_polygon([tip + Vector2.from_angle(angle) * 10.0, tip + side, tip - side], tint)


func _draw_edges() -> void:
	var danger := _hurt * 0.8
	if player.health < 35.0 and not player.is_down():
		danger = maxf(danger, 0.30 + 0.12 * sin(_clock * 6.0))
	var tint := HOT if danger > 0.0 else Color.BLACK
	_frame(150.0, Color(tint, danger * 0.6))
	if story.is_dead_hour():
		_frame(260.0, Color(0, 0, 0, 0.55 + 0.35 * dread))
	if player.is_hidden():
		_frame(230.0, Color(0, 0, 0, 0.85))
	if _hurt > 0.0:
		var to := _hurt_from - player.global_position
		var angle := Vector2(to.x, to.z).rotated(camera_yaw).angle()
		draw_arc(size * 0.5, 190, angle - 0.4, angle + 0.4, 24, Color(HOT, _hurt), 10.0, true)


func _frame(wide: float, color: Color) -> void:
	if color.a <= 0.0:
		return
	var none := Color(color, 0.0)
	var a := [Vector2.ZERO, Vector2(size.x, 0), size, Vector2(0, size.y)]
	var b := [Vector2(wide, wide), Vector2(size.x - wide, wide), size - Vector2(wide, wide), Vector2(wide, size.y - wide)]
	for i in 4:
		var k := (i + 1) % 4
		draw_polygon([a[i], a[k], b[k], b[i]], [color, color, none, none])
