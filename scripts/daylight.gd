## Sun, moon, sky and street lamps for any hour of the day, and the rain.
extends Node3D

signal thunder

const Surfaces := preload("res://scripts/surfaces.gd")
## hour: sky low, sky high, sun colour, sun strength, ambient strength, street lamps
const HOURS := [
	[0.0, "2a3450", "0b1124", "9db4ea", 0.55, 1.25, 1.0],
	[5.0, "303b58", "101a33", "9db4ea", 0.50, 1.2, 1.0],
	[6.8, "c98b6a", "37507e", "ffb27a", 0.80, 0.80, 0.55],
	[9.0, "b3bfca", "5b7fae", "ffe9cc", 1.35, 0.95, 0.0],
	[13.0, "b9c6d2", "5a83b8", "fff4e2", 1.55, 1.0, 0.0],
	[17.0, "d0b08c", "57749f", "ffd09a", 1.35, 0.92, 0.0],
	[18.6, "b98a78", "34466f", "ffb488", 0.85, 0.95, 0.65],
	[20.0, "4d4a66", "18213f", "9aabdf", 0.48, 1.2, 1.0],
	[24.0, "2a3450", "0b1124", "9db4ea", 0.55, 1.25, 1.0],
]

var lamp_power := 1.0
var watcher: Node3D
var dead := 0.0  ## 1 in the hour that nobody remembers
var indoors := false  ## no rain falls through a ceiling
var _sun: DirectionalLight3D
var _environment: Environment
var _sky: ShaderMaterial
var _rain: CPUParticles3D
var _shown := -99.0
var _state := 0.0
var _wet := 0.0
var _flash := 0.0
var _next_strike := 3.0
var _fill: OmniLight3D


func _ready() -> void:
	_sky = ShaderMaterial.new()
	_sky.shader = load("res://shaders/sky.gdshader")
	_sky.set_shader_parameter("noise", Surfaces.texture("noise"))
	var sky := Sky.new()
	sky.sky_material = _sky
	sky.radiance_size = Sky.RADIANCE_SIZE_32
	sky.process_mode = Sky.PROCESS_MODE_QUALITY
	_environment = Environment.new()
	_environment.background_mode = Environment.BG_SKY
	_environment.sky = sky
	_environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_environment.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	_environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_environment.tonemap_exposure = 1.25
	_environment.tonemap_white = 2.6
	_environment.fog_enabled = true
	_environment.glow_enabled = true
	_environment.glow_intensity = 0.55
	_environment.glow_bloom = 0.04
	_environment.glow_hdr_threshold = 1.0
	_environment.adjustment_enabled = true
	_environment.adjustment_contrast = 1.06
	_environment.adjustment_saturation = 1.06
	var holder := WorldEnvironment.new()
	holder.environment = _environment
	add_child(holder)
	_sun = DirectionalLight3D.new()
	_sun.shadow_enabled = true
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	_sun.directional_shadow_max_distance = 70.0
	_sun.shadow_blur = 1.4
	add_child(_sun)
	# A soft light that touches people only, so nobody becomes a black cut-out at night.
	_fill = OmniLight3D.new()
	_fill.light_cull_mask = 2
	_fill.omni_range = 30.0
	_fill.omni_attenuation = 0.35
	_fill.light_specular = 0.6
	_fill.light_color = Color("b9c8f0")
	add_child(_fill)
	_rain = CPUParticles3D.new()
	_rain.amount = 420
	_rain.lifetime = 0.55
	_rain.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_rain.emission_box_extents = Vector3(9, 1, 9)
	_rain.direction = Vector3(0.08, -1, 0.03)
	_rain.spread = 1.5
	_rain.gravity = Vector3.ZERO
	_rain.initial_velocity_min = 17.0
	_rain.initial_velocity_max = 21.0
	_rain.particle_flag_align_y = true
	var drop := QuadMesh.new()
	drop.size = Vector2(0.007, 0.55)
	_rain.mesh = drop
	var water := StandardMaterial3D.new()
	water.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	water.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	water.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	water.billboard_keep_scale = true
	water.albedo_color = Color(0.72, 0.80, 0.95, 0.17)
	# Drops right in front of the lens would be white bars.
	water.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	water.distance_fade_min_distance = 1.5
	water.distance_fade_max_distance = 4.0
	_rain.material_override = water
	_rain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_rain)


func set_quality(level: int) -> void:
	_sun.shadow_enabled = level > 0
	_sun.directional_shadow_max_distance = [0.0, 45.0, 75.0][level]
	_environment.glow_enabled = level > 0
	_rain.amount = [140, 280, 460][level]


## `weather` holds cloud, rain, fog and storm, each from 0 to 1.
func show_hour(hour: float, weather: Dictionary, delta: float) -> void:
	if watcher:
		_fill.global_position = watcher.global_position + watcher.global_basis * Vector3(1.6, 2.6, 0.0)
		_rain.global_position = watcher.global_position + Vector3(0, 7.5, 0)
	_rain.emitting = weather["rain"] > 0.05 and not indoors
	_rain.visible = not indoors
	# Streets get wet quickly and dry slowly.
	_wet = move_toward(_wet, weather["rain"], delta * (0.12 if weather["rain"] > _wet else 0.012))
	RenderingServer.global_shader_parameter_set("rain", weather["rain"])
	RenderingServer.global_shader_parameter_set("wetness", clampf(maxf(_wet, 0.42 * lamp_power), 0.1, 0.95))
	_lightning(weather["storm"], delta)
	var state := weather["cloud"] * 3.0 + weather["fog"] * 7.0 + _flash * 50.0 + dead * 11.0 as float
	if absf(state - _state) > 0.01:
		_state = state
		_shown = -99.0
	if absf(hour - _shown) < 0.02:
		return
	_shown = hour
	var after := 1
	while HOURS[after][0] < hour:
		after += 1
	var a: Array = HOURS[after - 1]
	var b: Array = HOURS[after]
	var t: float = (hour - a[0]) / (b[0] - a[0])
	var low := Color(a[1]).lerp(Color(b[1]), t)
	var high := Color(a[2]).lerp(Color(b[2]), t)
	var tint := Color(a[3]).lerp(Color(b[3]), t)
	lamp_power = lerpf(a[6], b[6], t)
	var cloud: float = weather["cloud"]
	var fog: float = weather["fog"]
	# Cloud takes the colour out of the sky; a dark day switches the lamps on.
	var grey := low.lerp(high, 0.4)
	grey = Color(grey.v, grey.v, grey.v).lerp(grey, 0.4) * lerpf(0.72, 1.0, lamp_power)
	low = low.lerp(grey, cloud * 0.8)
	high = high.lerp(grey * 0.85, cloud * 0.85)
	lamp_power = maxf(lamp_power, 0.35 * weather["storm"])
	var bolt := Color("aebfff")
	low = low.lerp(bolt, _flash * 0.5)
	high = high.lerp(bolt, _flash * 0.6)
	# The dead hour has a light of its own: cold, from nowhere, and too little of it.
	low = low.lerp(Color("232c34"), dead)
	high = high.lerp(Color("05070c"), dead)
	tint = tint.lerp(Color("8fb0b8"), dead)
	_fill.light_energy = 0.85 * lamp_power * (1.0 - 0.5 * dead)
	# The sun by day, the moon by night, never straight down a street.
	var day := hour > 6.0 and hour < 19.3
	var along := (hour - 6.0) / 13.3 if day else fposmod(hour - 19.3, 24.0) / 10.7
	var height := lerpf(12.0, 58.0, sin(PI * clampf(along, 0.03, 0.97))) if day else 48.0
	_sun.rotation_degrees = Vector3(-height, lerpf(-118.0, 62.0, along) if day else -152.0, 0)
	_sun.light_color = tint
	_sun.light_energy = lerpf(a[4], b[4], t) * (1.0 - 0.72 * cloud * (1.0 - dead)) + _flash * 1.6
	_environment.ambient_light_color = low.lerp(high, 0.45).lerp(Color("8396bd"), 0.62 * lamp_power)
	_environment.ambient_light_energy = lerpf(a[5], b[5], t) * (1.0 + 0.15 * cloud) * (1.0 - 0.15 * dead) + _flash * 1.2
	_environment.adjustment_saturation = lerpf(0.84, 0.42, dead)
	_environment.adjustment_contrast = lerpf(1.10, 1.18, dead)
	_environment.fog_light_color = low.lerp(high, 0.25)
	_environment.fog_light_energy = 0.85
	_environment.fog_density = lerpf(0.003, 0.0065, lamp_power) + fog * 0.030
	_environment.fog_sky_affect = clampf(fog * 1.1 - 0.1, 0.0, 0.95)
	_sky.set_shader_parameter("low", low)
	_sky.set_shader_parameter("high", high)
	_sky.set_shader_parameter("sun_color", tint * (1.0 if day else 0.35))
	_sky.set_shader_parameter("sun_dir", _sun.global_basis.z)
	_sky.set_shader_parameter("stars", lamp_power * maxf(1.0 - cloud, dead))
	_sky.set_shader_parameter("cover", cloud)
	RenderingServer.global_shader_parameter_set("lamp_power", lamp_power * 4.2)
	RenderingServer.global_shader_parameter_set("night", lamp_power)
	RenderingServer.global_shader_parameter_set("sky_low", low)
	RenderingServer.global_shader_parameter_set("sky_high", high)


func _lightning(storm: float, delta: float) -> void:
	_flash = maxf(0.0, _flash - delta * 3.2)
	if storm < 0.5:
		return
	_next_strike -= delta
	if _next_strike <= 0.0:
		_next_strike = randf_range(5.0, 13.0)
		_flash = 1.0
		thunder.emit()


func strike() -> void:
	_flash = 1.0
