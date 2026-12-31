shader_type spatial;
// Inside the buildings you can enter: four ceiling lamps per lot, worked out from the street grid,
// so a lit shop costs no real lights. COLOR.a says how much of the lighting still works.
#include "res://shaders/city.gdshaderinc"

uniform sampler2D albedo_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float scale = 0.3;
uniform float relief = 0.5;
uniform float gloss = 14.0;
uniform float polish = 0.0;
uniform float texture_share = 1.0;

varying vec3 world;
varying vec3 normal_world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	normal_world = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	vec3 n = normalize(normal_world);
	vec3 a = abs(n);
	vec2 uv = (a.y > a.x && a.y > a.z ? world.xz : (a.x > a.z ? vec2(world.z, -world.y) : vec2(world.x, -world.y))) * scale;
	vec3 t = normalize(cross(vec3(0.0, 1.0, 0.01), n));
	vec3 bump = unpack(texture(normal_map, uv).rgb, relief);
	vec3 wn = normalize(t * bump.x + cross(n, t) * bump.y + n * bump.z);
	vec3 color = mix(vec3(0.6), texture(albedo_map, uv).rgb, texture_share) * COLOR.rgb;
	vec3 v = normalize(CAMERA_POSITION_WORLD - world);

	vec2 b, q;
	vec3 shine;
	vec3 light = room_light(world, wn, v, gloss, b, q, shine);
	shine *= polish;
	// Street light and daylight come in at the front.
	float front = smoothstep(13.0, 20.0, max(abs(b.x), abs(b.y)));
	vec3 outside = mix(sky_low.rgb * 0.9, vec3(0.30, 0.22, 0.14), min(lamp_power * 0.5, 1.0)) * front * 0.5;
	// Corners gather shadow.
	float corner = smoothstep(0.0, 0.9, 9.0 - abs(q.x) + 0.12) * smoothstep(0.0, 0.9, 9.0 - abs(q.y) + 0.12);
	float shade = mix(0.55, 1.0, corner) * mix(0.6, 1.0, smoothstep(0.0, 0.5, world.y + (a.y > 0.5 ? 1.0 : 0.0)));
	ALBEDO = color * shade * 0.7;
	EMISSION = color * shade * (light * COLOR.a + outside) + shine * COLOR.a;
	ROUGHNESS = 0.8;
	SPECULAR = 0.3;
	NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
}
