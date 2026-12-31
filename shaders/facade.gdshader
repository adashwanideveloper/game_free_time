shader_type spatial;
// A building front. UV is in metres. Windows are set back into the wall, and each one looks
// into a room of its own, traced in the shader.
#include "res://shaders/city.gdshaderinc"

uniform sampler2D brick_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D brick_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D concrete_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D concrete_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D shutter_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
global uniform float night;

const float GROUND = 4.4;
const float FLOOR = 3.3;

varying vec3 world;
varying vec3 face;
varying flat vec4 info; // style, seed, wall width in metres, 1 on a street front

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	face = NORMAL;
	info = vec4(floor(COLOR.r * 8.0 + 0.5), COLOR.g * 255.0, floor(COLOR.b * 64.0 + 0.5), COLOR.a);
}

vec3 room(vec2 at, vec2 size, float deep, vec3 ray, float id, bool shop) {
	// at: where the ray enters, from the lower left corner of the room.
	vec3 dir = 1.0 / max(abs(ray), vec3(0.0001));
	float tx = (ray.x > 0.0 ? size.x - at.x : at.x) * dir.x;
	float ty = (ray.y > 0.0 ? size.y - at.y : at.y) * dir.y;
	float tz = deep * dir.z;
	float t = min(tz, min(tx, ty));
	vec3 hit = vec3(at, 0.0) + vec3(ray.xy, abs(ray.z)) * t;
	float warm = fract(id * 7.13);
	vec3 paint = mix(vec3(0.75, 0.62, 0.45), vec3(0.55, 0.62, 0.66), step(0.6, warm));
	vec3 color = paint * 0.8;
	if (t == ty) {
		color = ray.y > 0.0 ? vec3(0.92) : vec3(0.28, 0.19, 0.12);
	} else if (t == tz) {
		vec2 q = hit.xy / size;
		// A door, pictures, or shelves for a shop.
		if (shop) {
			float shelf = step(0.18, fract(q.y * 6.0));
			float goods = hash21(vec2(floor(q.x * 26.0), floor(q.y * 6.0) + id * 31.0));
			color = mix(vec3(0.2), 0.25 + 0.75 * vec3(goods, fract(goods * 5.3), fract(goods * 11.7)), shelf);
		} else {
			float hang = step(abs(q.x - 0.3 - 0.4 * fract(id * 3.7)), 0.13) * step(abs(q.y - 0.55), 0.13);
			color = mix(color, vec3(0.16, 0.13, 0.12), hang);
			color = mix(color, vec3(0.25, 0.17, 0.11), step(q.y, 0.30) * step(abs(q.x - 0.65), 0.22));
		}
	}
	float bulb = length(hit - vec3(size.x * 0.5, size.y * 0.92, deep * 0.45));
	vec3 light = mix(vec3(1.0, 0.70, 0.38), vec3(0.86, 0.95, 1.0), shop ? 0.75 : step(0.72, fract(id * 13.7)));
	return color * light * (1.9 / (0.6 + bulb * bulb * 0.30));
}

void fragment() {
	float style = info.x, seed = info.y;
	vec3 n = normalize(face);
	vec3 side = normalize(cross(vec3(0.0, 1.0, 0.0), n));
	vec3 v = normalize(CAMERA_POSITION_WORLD - world);
	vec3 ray = vec3(-dot(v, side), -v.y, -max(dot(v, n), 0.05)); // into the wall
	vec2 p = UV;
	bool street = info.w > 0.5;
	bool low = p.y < GROUND;

	float want = low ? (street ? 4.6 : 6.0) : (style > 2.5 ? 1.7 : (style > 1.5 ? 2.6 : 3.1));
	float count = max(1.0, floor(info.z / want + 0.5));
	vec2 cell = vec2(info.z / count, low ? GROUND : FLOOR);
	vec2 at = vec2(p.x, low ? p.y : p.y - GROUND);
	vec2 id = floor(at / cell);
	vec2 q = at - id * cell;
	id.y += low ? 0.0 : 1.0;
	float luck = hash21(id * vec2(3.1, 7.7) + seed * 5.0 + n.xz * 13.0);

	// The opening: lower left, upper right.
	vec4 hole = style > 2.5 ? vec4(0.05, 0.42, cell.x - 0.05, FLOOR - 0.05)
		: vec4(cell.x * 0.5 - 0.62, 0.85, cell.x * 0.5 + 0.62, 2.65);
	if (style == 1.0) hole = vec4(0.45, 0.95, cell.x - 0.45, 2.6);
	bool shop = low && street;
	bool shutter = shop && luck < 0.34;
	if (low) hole = street ? vec4(0.30, 0.42, cell.x - 0.30, 3.05) : vec4(cell.x * 0.5 - 0.55, 0.0, cell.x * 0.5 + 0.55, 2.2);
	bool door = low && !street;
	bool blank = door && luck > 0.45;
	float recess = style > 2.5 ? 0.06 : (low ? 0.22 : 0.20);
	if (shutter) recess = 0.10;

	vec2 soft = fwidth(p) * 0.75;
	vec2 inside = smoothstep(hole.xy - soft, hole.xy + soft, q) * (1.0 - smoothstep(hole.zw - soft, hole.zw + soft, q));
	float open = blank ? 0.0 : inside.x * inside.y;

	// The wall itself.
	vec2 uv = vec2(p.x, -p.y) * (style < 0.5 ? 0.80 : 0.40);
	vec3 wall, bump;
	// Buildings differ in how dark and how warm they are, never in some odd hue.
	vec3 tone = mix(vec3(1.10, 0.98, 0.84), vec3(0.84, 0.88, 0.92), fract(seed * 0.37)) * (0.62 + 0.55 * fract(seed * 0.61));
	if (style < 0.5) {
		wall = texture(brick_a, uv).rgb * mix(vec3(1.02, 1.0, 0.92), tone * vec3(1.0, 1.02, 0.94), 0.7);
		bump = unpack(texture(brick_n, uv).rgb, 1.9);
	} else {
		wall = texture(concrete_a, uv).rgb * mix(vec3(0.95), tone, style > 1.5 ? 0.45 : 0.15) * 0.82;
		bump = unpack(texture(concrete_n, uv).rgb, 2.6);
	}
	if (style > 2.5) wall = vec3(0.19, 0.18, 0.165);
	// Rain streaks below sills, soot near the ground, a stone course between shop and flats.
	float grime = texture(noise, vec2(p.x * 0.21, p.y * 0.018) + seed * 0.13).g;
	wall *= 0.62 + 0.62 * grime;
	wall *= mix(0.55, 1.0, smoothstep(0.0, 1.3, p.y));
	if (!low && style < 2.5) {
		float under = step(hole.x - 0.1, q.x) * step(q.x, hole.z + 0.1) * smoothstep(-0.9, 0.0, q.y - hole.y) * step(q.y, hole.y);
		wall *= 1.0 - 0.38 * under * smoothstep(0.35, 0.7, texture(noise, vec2(p.x * 0.9, p.y * 0.05)).r);
		vec2 trim = smoothstep(hole.xy - vec2(0.13, 0.15) - soft, hole.xy - vec2(0.13, 0.15) + soft, q) * (1.0 - smoothstep(hole.zw + vec2(0.13, 0.20) - soft, hole.zw + vec2(0.13, 0.20) + soft, q));
		float frame = trim.x * trim.y * step(style, 0.5);
		vec3 stone = texture(concrete_a, uv).rgb * 0.95 * (0.65 + 0.5 * grime);
		wall = mix(wall, stone, frame);
		bump = mix(bump, vec3(0.0, 0.0, 1.0), frame);
	}
	if (shop) {
		vec3 trim_color = mix(vec3(0.11, 0.12, 0.13), 0.42 * tone * vec3(0.6, 0.5, 0.45), step(0.4, fract(seed * 0.29)));
		wall = trim_color * (0.7 + 0.5 * grime);
		bump = vec3(0.0, 0.0, 1.0);
	}

	vec3 color = wall;
	vec3 glow = vec3(0.0);
	float rough = 0.9, gloss = 12.0, mirror = 0.0;
	vec3 world_n = normalize(side * bump.x + vec3(0.0, 1.0, 0.0) * bump.y + n * bump.z);

	if (open > 0.002) {
		// Slide back along the ray to the glass; missing it means looking at the side of the opening.
		vec2 g = q + ray.xy / -ray.z * recess;
		vec3 c;
		bool reveal = g.x < hole.x || g.x > hole.z || g.y < hole.y || g.y > hole.w;
		if (reveal) {
			c = wall * 0.42;
			rough = 0.9;
			world_n = g.y < hole.y ? vec3(0.0, 1.0, 0.0) : (g.y > hole.w ? vec3(0.0, -1.0, 0.0) : side * (g.x < hole.x ? 1.0 : -1.0));
		} else if (shutter || door) {
			float rib = fract(g.y * (shutter ? 9.0 : 0.9));
			c = (shutter ? texture(shutter_a, g * vec2(0.45, -0.45)).rgb * 0.75 : vec3(0.16, 0.19, 0.20)) * (0.55 + 0.5 * grime) * (shutter ? 1.0 : smoothstep(0.0, 0.05, rib));
			world_n = normalize(n + vec3(0.0, shutter ? (rib - 0.5) * 0.9 : 0.0, 0.0));
			rough = 0.55;
			gloss = 30.0;
			// Someone has been here with a spray can.
			vec2 tag = vec2(g.x * 0.6 + luck * 9.0, g.y * 0.8);
			float spray = texture(noise, tag * vec2(0.23, 0.4)).b;
			c = mix(c, vec3(0.45, 0.10, 0.16) * vec3(1.0, 1.0 + luck, 2.0 - luck), step(0.2, luck) * smoothstep(0.025, 0.005, abs(spray - 0.5)) * step(0.7, g.y) * step(g.y, 2.1));
		} else {
			vec2 w = g - hole.xy;
			vec2 size = hole.zw - hole.xy;
			vec2 bars = shop ? vec2(size.x * 0.5, 9.0) : (style > 1.5 ? vec2(9.0) : vec2(size.x * 0.5, size.y * 0.5));
			float bar = max(1.0 - smoothstep(0.025, 0.035 + soft.x, abs(w.x - bars.x)), 1.0 - smoothstep(0.03, 0.04 + soft.y, abs(w.y - bars.y)));
			vec2 border = min(w, size - w);
			bar = max(bar, 1.0 - smoothstep(0.05, 0.06 + soft.x, min(border.x, border.y)));
			if (bar > 0.5) {
				c = style < 0.5 ? vec3(0.34, 0.33, 0.30) : vec3(0.055);
				if (shop) c = vec3(0.04);
				rough = 0.5;
			} else {
				float asleep = hash21(id * 1.7 + seed);
				bool lit = shop ? luck > 0.55 : asleep < (style > 2.5 ? 0.30 : 0.36);
				vec3 inner = room(g, cell, shop ? 5.5 : 4.0, normalize(ray), luck, shop);
				// Curtains and blinds.
				float drawn = fract(luck * 17.0);
				float cloth = !shop && style < 2.5 && drawn < 0.45 ? step(g.y, hole.y + size.y) * (drawn < 0.2 ? 1.0 : step(size.x * 0.27, abs(w.x - size.x * 0.5))) : 0.0;
				vec3 curtain = mix(vec3(0.62, 0.50, 0.36), vec3(0.42, 0.44, 0.48), step(0.5, fract(luck * 29.0))) * (0.75 + 0.25 * sin(w.x * 42.0));
				inner = mix(inner, curtain * (lit ? 0.85 : 0.25), cloth);
				glow = lit ? inner * mix(0.10, 0.62, night) * (shop ? 1.3 : 1.0) * mix(0.02, 1.0, grid_on) : inner * 0.022;
				c = vec3(0.015, 0.018, 0.022);
				world_n = normalize(n + (texture(noise, p * 0.4).rgb - 0.5).x * side * 0.03);
				rough = 0.06;
				gloss = 260.0;
				mirror = 0.05 + 0.85 * pow(1.0 - max(dot(v, n), 0.0), 4.0);
			}
		}
		color = mix(wall, c, open);
		glow *= open;
	}

	vec3 lamp, shine;
	street_light(world + n * 0.05, world_n, v, gloss, lamp, shine);
	if (mirror == 0.0) shine *= mix(0.12, 0.4, wetness);
	ALBEDO = color;
	EMISSION = color * lamp + shine * 0.6 + glow + sky_mirror(v, world_n) * mirror * open;
	ROUGHNESS = rough;
	SPECULAR = 0.4;
	NORMAL = normalize((VIEW_MATRIX * vec4(world_n, 0.0)).xyz);
}
