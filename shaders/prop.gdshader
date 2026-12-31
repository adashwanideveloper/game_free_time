shader_type spatial;
// Scanned furniture and street things. They have their own UVs, and stand under the street lamps
// or the ceiling lamps of a building, whichever is over them.
#include "res://shaders/city.gdshaderinc"

uniform sampler2D albedo_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 tint = vec3(1.0);
uniform float gloss = 26.0;
uniform float polish = 0.14;
uniform float lit = 1.0; // 0 where the ceiling lamps are broken

varying vec3 world;
varying vec3 side_world;
varying vec3 up_world;
varying vec3 normal_world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	normal_world = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	side_world = normalize(MODEL_NORMAL_MATRIX * TANGENT);
	up_world = normalize(MODEL_NORMAL_MATRIX * BINORMAL);
}

void fragment() {
	vec3 bump = unpack(texture(normal_map, UV).rgb, 1.0);
	vec3 wn = normalize(normalize(side_world) * bump.x + normalize(up_world) * bump.y + normalize(normal_world) * bump.z);
	vec3 color = texture(albedo_map, UV).rgb * tint;
	vec3 v = normalize(CAMERA_POSITION_WORLD - world);
	vec2 b, q;
	vec3 glint;
	vec3 room = room_light(world, wn, v, gloss, b, q, glint);
	float inside = step(max(abs(q.x), abs(q.y)), 8.95) * step(world.y, 3.7);
	vec3 lamp, shine;
	street_light(world, wn, v, gloss, lamp, shine);
	float front = smoothstep(13.0, 20.0, max(abs(b.x), abs(b.y)));
	vec3 indoors = room * lit * 0.85 + mix(sky_low.rgb * 0.9, vec3(0.30, 0.22, 0.14), min(lamp_power * 0.5, 1.0)) * front * 0.5 + 0.02;
	float foot = mix(0.55, 1.0, smoothstep(0.0, 0.35, world.y));
	ALBEDO = color * foot * mix(1.0, 0.7, inside);
	EMISSION = color * foot * mix(lamp, indoors, inside) + mix(shine, glint * lit, inside) * polish;
	ROUGHNESS = 0.75;
	SPECULAR = 0.3;
	NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
}
