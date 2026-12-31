## Short-lived effects: sparks, blood, smoke, fire and flashes of light.
extends Node3D

const LOOKS := {
	"spark": {"count": 22, "color": Color(4.0, 2.0, 0.7), "size": 0.022, "speed": 6.0, "life": 0.45, "gravity": 9.0, "stretch": true},
	"blood": {"count": 26, "color": Color(0.24, 0.012, 0.01), "size": 0.05, "speed": 4.2, "life": 0.6, "gravity": 11.0, "stretch": false},
	"smoke": {"count": 12, "color": Color(0.55, 0.58, 0.64, 0.20), "size": 0.26, "speed": 1.5, "life": 0.9, "gravity": -0.5, "stretch": false},
	"dust": {"count": 14, "color": Color(0.42, 0.40, 0.37, 0.5), "size": 0.10, "speed": 1.9, "life": 0.7, "gravity": 2.0, "stretch": false},
	"black": {"count": 34, "color": Color(0.01, 0.01, 0.014, 0.85), "size": 0.16, "speed": 2.6, "life": 1.1, "gravity": -0.8, "stretch": false},
	"fire": {"count": 40, "color": Color(4.0, 1.5, 0.35, 0.9), "size": 0.75, "speed": 9.0, "life": 0.42, "gravity": -3.0, "stretch": false},
	"plume": {"count": 26, "color": Color(0.10, 0.10, 0.11, 0.55), "size": 1.5, "speed": 3.4, "life": 2.4, "gravity": -1.3, "stretch": false},
	"glass": {"count": 26, "color": Color(0.7, 0.85, 1.0, 0.8), "size": 0.05, "speed": 3.4, "life": 0.7, "gravity": 10.0, "stretch": false},
}

var _materials := {}
var _soft: GradientTexture2D


func _ready() -> void:
	_soft = GradientTexture2D.new()
	_soft.fill = GradientTexture2D.FILL_RADIAL
	_soft.fill_from = Vector2(0.5, 0.5)
	_soft.fill_to = Vector2(1.0, 0.5)
	var gradient := Gradient.new()
	gradient.set_color(0, Color.WHITE)
	gradient.set_color(1, Color(1, 1, 1, 0))
	_soft.gradient = gradient


func _material(look: String) -> StandardMaterial3D:
	if not _materials.has(look):
		var made := StandardMaterial3D.new()
		made.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		made.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		made.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		made.albedo_texture = _soft
		made.albedo_color = LOOKS[look]["color"]
		_materials[look] = made
	return _materials[look]


func burst(look: String, at: Vector3, toward := Vector3.UP, amount := 1.0) -> void:
	var info: Dictionary = LOOKS[look]
	var made := CPUParticles3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(1.0, 1.0) * float(info["size"])
	if info["stretch"]:
		quad.size.y *= 4.0
		made.particle_flag_align_y = true
	quad.material = _material(look)
	made.mesh = quad
	made.one_shot = true
	made.explosiveness = 0.95
	made.amount = maxi(4, int(info["count"] * amount))
	made.lifetime = info["life"]
	made.direction = toward
	made.spread = 42.0
	made.initial_velocity_min = info["speed"] * 0.3
	made.initial_velocity_max = info["speed"]
	made.gravity = Vector3(0, -info["gravity"], 0)
	made.scale_amount_min = 0.4
	made.scale_amount_max = 1.4
	var shrink := Curve.new()
	shrink.add_point(Vector2(0, 1))
	shrink.add_point(Vector2(1, 0))
	made.scale_amount_curve = shrink
	made.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	made.emission_sphere_radius = 0.10
	made.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(made)
	made.global_position = at
	made.emitting = true
	_later(made, info["life"] + 0.3)


func _later(node: Node, seconds: float) -> void:
	get_tree().create_timer(seconds, false).timeout.connect(node.queue_free)


## A grenade or rocket going off.
func explode(at: Vector3) -> void:
	flash(at + Vector3(0, 0.8, 0), Color("ffb060"), 16.0, 0.5, 18.0)
	burst("fire", at + Vector3(0, 0.5, 0))
	burst("plume", at + Vector3(0, 0.6, 0))
	burst("spark", at + Vector3(0, 0.4, 0), Vector3.UP, 2.4)
	burst("dust", at, Vector3.UP, 2.0)


## The streak of a bullet, gone in a blink.
func tracer(from: Vector3, to: Vector3, color := Color(3.0, 1.9, 0.9)) -> void:
	var length := from.distance_to(to)
	if length < 0.5:
		return
	var beam := BoxMesh.new()
	beam.size = Vector3(0.018, 0.018, 1.0)
	var shine := StandardMaterial3D.new()
	shine.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shine.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shine.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	shine.albedo_color = color
	var streak := MeshInstance3D.new()
	streak.mesh = beam
	streak.material_override = shine
	streak.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(streak)
	var way := (to - from).normalized()
	streak.global_transform = Transform3D(Basis.looking_at(way, Vector3.UP if absf(way.y) < 0.98 else Vector3.RIGHT).scaled_local(Vector3(1, 1, length)), (from + to) * 0.5)
	var fade := streak.create_tween()
	fade.tween_property(shine, "albedo_color:a", 0.0, 0.11)
	fade.tween_callback(streak.queue_free)


## Fire and smoke at the end of a barrel.
func muzzle(at: Vector3, way: Vector3) -> void:
	flash(at + way * 0.2, Color("ffc070"), 6.0, 0.09, 8.0)
	burst("spark", at, way, 0.6)
	burst("smoke", at + way * 0.1, way, 1.0)
	var star := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(0.55, 0.55)
	var shine := StandardMaterial3D.new()
	shine.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shine.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	shine.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shine.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	shine.albedo_texture = _soft
	shine.albedo_color = Color(4.0, 2.4, 0.9)
	star.mesh = quad
	star.material_override = shine
	star.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(star)
	star.global_position = at + way * 0.08
	var fade := star.create_tween()
	fade.tween_property(shine, "albedo_color:a", 0.0, 0.07)
	fade.tween_callback(star.queue_free)


func flash(at: Vector3, color: Color, energy := 5.0, seconds := 0.18, reach := 6.0) -> void:
	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = energy
	light.omni_range = reach
	add_child(light)
	light.global_position = at
	var fade := light.create_tween()
	fade.tween_property(light, "light_energy", 0.0, seconds)
	fade.tween_callback(light.queue_free)
