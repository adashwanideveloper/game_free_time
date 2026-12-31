shader_type spatial;
// Kerbs, ledges, pipes, cars: anything solid that stands under the street lamps.
#include "res://shaders/city.gdshaderinc"

uniform sampler2D albedo_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 tint = vec3(1.0);
uniform float texture_share = 1.0;
uniform float scale = 0.3;
uniform float relief = 0.6;
uniform float roughness = 0.85;
uniform float metal = 0.0;
uniform float mirror = 0.0; // how much sky a polished surface shows
uniform float road_dirt = 0.0; // spray and dust on the lower half of a car
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform bool grid_uv = true; // lay the texture on by position instead of by UV

varying vec3 world;
varying vec3 normal_world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	normal_world = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	vec3 n = normalize(normal_world);
	vec3 a = abs(n);
	vec2 uv = UV;
	vec3 t = normalize(cross(vec3(0.0, 1.0, 0.01), n));
	if (grid_uv) uv = (a.y > a.x && a.y > a.z ? world.xz : (a.x > a.z ? vec2(world.z, -world.y) : vec2(world.x, -world.y))) * scale;
	vec3 bump = unpack(texture(normal_map, uv).rgb, relief);
	vec3 color = mix(vec3(0.6), texture(albedo_map, uv).rgb, texture_share) * COLOR.rgb * tint;
	vec3 wn = normalize(t * bump.x + cross(n, t) * bump.y + n * bump.z);
	vec3 v = normalize(CAMERA_POSITION_WORLD - world);
	float dirt = 0.0;
	float polish = mirror;
	if (road_dirt > 0.0) {
		vec4 speck = texture(noise, uv * vec2(0.55, 0.25) + 0.37);
		vec4 fine = texture(noise, uv * 3.1);
		dirt = road_dirt * clamp((0.85 - world.y) * 1.1 + (speck.r - 0.5) * 0.5 + (fine.g - 0.5) * 0.25, 0.0, 1.0);
		color = mix(color, vec3(0.085, 0.075, 0.062), dirt * 0.75);
		wn = normalize(wn + (fine.rgb - 0.5) * (0.015 + 0.03 * wetness));
		polish *= 1.0 - 0.8 * dirt;
	}
	float gloss = mix(10.0, 380.0, pow(1.0 - roughness, 1.5));
	vec3 lamp, shine;
	street_light(world, wn, v, gloss, lamp, shine);
	vec2 b, q;
	vec3 glint;
	vec3 room = room_light(world, wn, v, gloss, b, q, glint);
	float inside = step(max(abs(q.x), abs(q.y)), 8.9) * step(world.y, 3.6); // a car in a garage
	lamp += room * inside * 0.75;
	shine += glint * inside;
	float fresnel = 0.04 + 0.96 * pow(1.0 - max(dot(wn, v), 0.0), 5.0);
	ALBEDO = color;
	EMISSION = color * lamp + shine * mix(vec3(0.5), color * 2.0, metal) * mix(0.25, 1.0, 1.0 - roughness) * (1.0 - 0.7 * dirt)
		+ (road_dirt > 0.0 ? street_mirror(world, v, wn) : sky_mirror(v, wn)) * polish * (1.0 - 0.7 * inside) * mix(vec3(fresnel), max(color, vec3(fresnel)), metal);
	ROUGHNESS = roughness;
	METALLIC = metal * 0.6;
	NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
}
