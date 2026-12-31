## Every material in the game, made once and shared.
## Meshes name their materials ("leather", "paint"...); dress() swaps in the real ones.
extends RefCounted

const CAR_COLORS := ["2a2d34", "7d8288", "4f1614", "1d2b45", "a5a298", "2c3a2f", "6a5836"]

static var _made := {}


static func texture(name: String) -> Texture2D:
	return load("res://assets/textures/%s.webp" % name)


static func material(name: String) -> Material:
	if not _made.has(name):
		_made[name] = _make(name)
	return _made[name]


## `paint` replaces the colour of "paint" surfaces, so every car can have its own.
static func dress(root: Node, paint := "paint", dark := false, held := false) -> void:
	for node in root.find_children("*", "MeshInstance3D", true, false):
		for i in node.mesh.get_surface_count():
			var original: Material = node.mesh.surface_get_material(i)
			if original:
				var name := original.resource_name
				if name == "paint":
					name = paint
				elif name.begins_with("prop_"):
					name = "held_" + name.trim_prefix("prop_") if held else name + (":dark" if dark else "")
				node.set_surface_override_material(i, material(name))


static func _shader(file: String, textures: Dictionary) -> ShaderMaterial:
	var made := ShaderMaterial.new()
	made.shader = load("res://shaders/%s.gdshader" % file)
	for slot in textures:
		made.set_shader_parameter(slot, texture(textures[slot]))
	return made


static func _indoor(source: String, values: Dictionary) -> ShaderMaterial:
	var made := _shader("interior", {"albedo_map": source + "_a", "normal_map": source + "_n"})
	for key in values:
		made.set_shader_parameter(key, values[key])
	return made


static func _solid(source: String, values: Dictionary) -> ShaderMaterial:
	var made := _shader("solid", {"albedo_map": source + "_a", "normal_map": source + "_n", "noise": "noise"})
	for key in values:
		made.set_shader_parameter(key, values[key])
	return made


static func _picture(name: String) -> Texture2D:
	var path := "res://assets/props/%s.webp" % name
	return load(path) if ResourceLoader.exists(path) else null


## "prop_sofa" stands in the city; "prop_sofa:dark" in a building whose lamps are broken;
## "held_pistol" is in someone's hand, lit like the hand.
static func _prop(name: String) -> Material:
	var id := name.trim_prefix("prop_").trim_prefix("held_").get_slice(":", 0)
	if name.begins_with("held_"):
		var held := StandardMaterial3D.new()
		held.albedo_texture = _picture(id + "_a")
		held.albedo_color = Color(1.15, 1.15, 1.15)
		held.normal_enabled = true
		held.normal_texture = _picture(id + "_n")
		held.roughness_texture = _picture(id + "_r")
		held.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
		held.metallic = 0.35
		return held
	var made := ShaderMaterial.new()
	made.shader = load("res://shaders/prop.gdshader")
	made.set_shader_parameter("albedo_map", _picture(id + "_a"))
	made.set_shader_parameter("normal_map", _picture(id + "_n"))
	made.set_shader_parameter("lit", 0.08 if name.ends_with(":dark") else 1.0)
	return made


static func _make(name: String) -> Material:
	if name.begins_with("prop_") or name.begins_with("held_"):
		return _prop(name)
	if name.begins_with("car"):
		var color := Color(CAR_COLORS[int(name.trim_prefix("car")) % CAR_COLORS.size()]).srgb_to_linear()
		return _solid("paint", {"tint": Vector3(color.r, color.g, color.b) * 2.3, "texture_share": 0.0, "relief": 0.0, "roughness": 0.14, "mirror": 1.6, "metal": 0.2, "road_dirt": 0.9})
	match name:
		"ground":
			return _shader("ground", {"asphalt_a": "asphalt_a", "asphalt_n": "asphalt_n", "paving_a": "paving_a", "paving_n": "paving_n", "noise": "noise"})
		"facade":
			return _shader("facade", {"brick_a": "brick_a", "brick_n": "brick_n", "concrete_a": "concrete_a", "concrete_n": "concrete_n", "shutter_a": "shutter_a", "noise": "noise"})
		"stone":
			return _solid("concrete", {"scale": 0.45, "relief": 2.6})
		"steel":
			return _solid("iron", {"scale": 0.8, "roughness": 0.5, "metal": 0.5, "mirror": 0.25, "tint": Vector3.ONE * 1.4})
		"paint":
			return _solid("paint", {"scale": 0.6, "texture_share": 0.6, "roughness": 0.5, "mirror": 0.15, "tint": Vector3.ONE * 1.6})
		"glass":
			return _solid("paint", {"tint": Vector3.ONE * 0.02, "texture_share": 0.0, "relief": 0.0, "roughness": 0.05, "mirror": 2.6, "road_dirt": 0.35})
		"chrome":
			return _solid("iron", {"texture_share": 0.2, "relief": 0.1, "roughness": 0.25, "metal": 0.8, "mirror": 0.8, "tint": Vector3.ONE * 1.2})
		"rubber", "plate":
			return _solid("paint", {"texture_share": 0.0, "relief": 0.0, "roughness": 0.65, "tint": Vector3.ONE * 1.6, "mirror": 0.08})
		"headlamp":
			return _solid("paint", {"tint": Vector3.ONE * 1.1, "texture_share": 0.0, "relief": 0.0, "roughness": 0.08, "mirror": 0.8})
		"taillamp":
			return _solid("paint", {"tint": Vector3(0.45, 0.01, 0.01), "texture_share": 0.0, "relief": 0.0, "roughness": 0.1, "mirror": 0.6})
		"indoor_floor":
			return _indoor("tiles", {"scale": 0.42, "relief": 3.0, "gloss": 90.0, "polish": 0.5})
		"indoor_wood":
			return _indoor("planks", {"scale": 0.5, "relief": 2.0, "gloss": 60.0, "polish": 0.3})
		"indoor_asphalt":
			return _indoor("asphalt", {"scale": 0.35, "relief": 1.6, "gloss": 40.0, "polish": 0.25})
		"indoor_bare":
			return _indoor("concrete", {"scale": 0.4, "relief": 2.0})
		"indoor_wall":
			return _indoor("plaster", {"scale": 0.4, "relief": 2.5})
		"indoor_ceiling":
			return _indoor("paving", {"scale": 0.55, "relief": 1.5, "texture_share": 0.5})
		"indoor_item":
			return _indoor("paint", {"scale": 0.8, "texture_share": 0.35, "relief": 0.2, "gloss": 40.0, "polish": 0.18})
		"pane":
			var pane := StandardMaterial3D.new()
			pane.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			pane.cull_mode = BaseMaterial3D.CULL_DISABLED
			pane.albedo_color = Color(0.45, 0.55, 0.62, 0.13)
			pane.roughness = 0.06
			pane.metallic_specular = 0.9
			return pane
		"tube":
			return glow(Color("f2f6ff"), 2.4)
		"cooler":
			return glow(Color("bfe2ff"), 0.9)
		"lamp_warm":
			return glow(Color("ffb060"), 3.2)
		"lamp_cold":
			return glow(Color("dbe9ff"), 3.2)
		"alarm":
			return glow(Color("ff2418"), 4.0)
		"medical":
			return glow(Color("35ff8a"), 1.6)
		"dial":
			return glow(Color("ffe9b8"), 0.55)
		"eye":
			var eye := StandardMaterial3D.new()
			eye.vertex_color_use_as_albedo = true
			eye.roughness = 0.12
			return eye
	return _worn(name)


## Clothes, skin and hair: lit by real lights, because people move.
static func _worn(name: String) -> StandardMaterial3D:
	var source := {"hair": "cloth", "iron": "iron"}.get(name, name) as String
	var made := StandardMaterial3D.new()
	made.vertex_color_use_as_albedo = true
	made.albedo_texture = texture(source + "_a")
	made.normal_enabled = true
	made.normal_texture = texture(source + "_n")
	var packed := texture(source + "_r")
	made.roughness_texture = packed
	made.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	match name:
		"skin":
			made.normal_scale = 0.8
			made.rim_enabled = true
			made.rim = 0.2
			made.rim_tint = 0.6
		"cloth":
			made.albedo_color = Color(1.7, 1.7, 1.7)
			made.normal_scale = 0.7
			made.rim_enabled = true
			made.rim = 0.35
			made.rim_tint = 0.4
		"leather":
			made.albedo_color = Color(1.7, 1.7, 1.7)
			made.normal_scale = 0.5
			made.roughness = 0.7
		"hair":
			made.cull_mode = BaseMaterial3D.CULL_DISABLED
			made.normal_enabled = false
			made.roughness = 0.85
			made.metallic_specular = 0.25
		"iron":
			made.metallic = 0.6
	return made


static func glow(color: Color, energy: float) -> StandardMaterial3D:
	var made := StandardMaterial3D.new()
	made.albedo_color = Color.BLACK
	made.emission_enabled = true
	made.emission = color
	made.emission_energy_multiplier = energy
	return made
