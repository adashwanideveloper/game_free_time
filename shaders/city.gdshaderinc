// Shared by everything in the city: the street lamps, worked out from the street grid itself,
// so a thousand lamps cost no real lights at all, and a cheap reflection of the sky.
global uniform float lamp_power;
global uniform float wetness;
global uniform float rain;
global uniform float grid_on; // 1 while the city has electricity, 0 in the dead hour
global uniform vec4 sky_low : source_color;
global uniform vec4 sky_high : source_color;

const float PITCH = 56.0;
const float EDGE = 112.0;

float hash21(vec2 p) {
	p = fract(p * vec2(0.1031, 0.1130));
	p += dot(p, p.yx + 33.33);
	return fract((p.x + p.y) * p.x * 97.31);
}

void one_lamp(vec2 at, vec3 p, vec3 n, vec3 v, float gloss, inout vec3 diffuse, inout vec3 shine) {
	if (max(abs(at.x), abs(at.y)) > EDGE + 1.0) return;
	vec3 to = vec3(at.x, 6.3, at.y) - p;
	float d2 = dot(to, to);
	float fade = 1.0 - d2 / 330.0;
	if (fade <= 0.0) return;
	float id = hash21(floor(at) + 71.0);
	vec3 tint = id < 0.62 ? vec3(1.0, 0.60, 0.27) : vec3(0.72, 0.84, 1.0);
	tint *= id > 0.93 ? 0.08 : 1.0;
	vec3 l = to * inversesqrt(d2);
	float power = fade * fade * 13.0 / (6.0 + d2 * 0.42);
	// Lamps have a hood, so little light goes up.
	power *= smoothstep(-0.25, 0.35, l.y);
	diffuse += tint * power * max(0.0, dot(n, l) * 0.88 + 0.12);
	vec3 h = normalize(l + v);
	shine += tint * power * pow(max(dot(n, h), 0.0), gloss) * (0.05 + gloss * 0.02);
}

void street_light(vec3 p, vec3 n, vec3 v, float gloss, out vec3 diffuse, out vec3 shine) {
	diffuse = vec3(0.0);
	shine = vec3(0.0);
	if (lamp_power < 0.01) return;
	vec2 c = (floor(p.xz / PITCH) + 0.5) * PITCH;
	vec2 b = p.xz - c;
	vec2 s = vec2(b.x < 0.0 ? -1.0 : 1.0, b.y < 0.0 ? -1.0 : 1.0);
	one_lamp(c + vec2(10.0, s.y * 24.4), p, n, v, gloss, diffuse, shine);
	one_lamp(c + vec2(-10.0, s.y * 24.4), p, n, v, gloss, diffuse, shine);
	one_lamp(c + vec2(s.x * 24.4, 10.0), p, n, v, gloss, diffuse, shine);
	one_lamp(c + vec2(s.x * 24.4, -10.0), p, n, v, gloss, diffuse, shine);
	one_lamp(c + vec2(10.0, s.y * 31.6), p, n, v, gloss, diffuse, shine);
	one_lamp(c + vec2(-10.0, s.y * 31.6), p, n, v, gloss, diffuse, shine);
	one_lamp(c + vec2(s.x * 31.6, 10.0), p, n, v, gloss, diffuse, shine);
	one_lamp(c + vec2(s.x * 31.6, -10.0), p, n, v, gloss, diffuse, shine);
	// Buildings keep the light out of the alleys.
	float inside = 20.05 - max(abs(b.x), abs(b.y));
	float open = 1.0 - smoothstep(0.0, 6.5, inside);
	diffuse *= lamp_power * open;
	shine *= lamp_power * open;
	// What the wet streets and lit windows throw back, so no corner is ever pure black.
	diffuse += vec3(0.13, 0.155, 0.225) * lamp_power * (0.75 + 0.25 * n.y);
}

// The four ceiling lamps of a building you can enter. `b` is the place in the block, `q` in the building.
vec3 room_light(vec3 p, vec3 n, vec3 v, float gloss, out vec2 b, out vec2 q, out vec3 shine) {
	vec2 block = (floor(p.xz / PITCH) + 0.5) * PITCH;
	b = p.xz - block;
	vec2 side = vec2(b.x < 0.0 ? -1.0 : 1.0, b.y < 0.0 ? -1.0 : 1.0);
	q = b - side * 11.0;
	vec3 tint = hash21(block + side * 11.0 + 200.0) < 0.45 ? vec3(1.0, 0.80, 0.56) : vec3(0.82, 0.93, 1.0);
	vec3 light = vec3(0.36);
	shine = vec3(0.0);
	for (int i = 0; i < 4; i++) {
		vec3 to = vec3(i < 2 ? -4.5 : 4.5, 3.5, (i & 1) == 0 ? -4.5 : 4.5) - vec3(q.x, p.y, q.y);
		float d2 = dot(to, to);
		vec3 l = to * inversesqrt(d2);
		float power = 12.0 / (4.0 + d2);
		light += power * max(0.0, dot(n, l) * 0.75 + 0.25);
		shine += tint * power * pow(max(dot(n, normalize(l + v)), 0.0), gloss);
	}
	shine *= grid_on;
	return light * tint * mix(0.035, 1.0, grid_on);
}

vec3 sky_mirror(vec3 v, vec3 n) {
	vec3 r = reflect(-v, n);
	return mix(sky_low.rgb, sky_high.rgb, smoothstep(0.0, 0.6, r.y)) * smoothstep(-0.25, 0.05, r.y);
}

// What polish shows in a street at night: fronts with lit windows, and lamps passing over.
vec3 street_mirror(vec3 p, vec3 v, vec3 n) {
	vec3 r = reflect(-v, n);
	float up = r.y;
	vec2 cell = vec2((atan(r.x, r.z) + (p.x - p.z) * 0.035) * 7.0, up * 11.0);
	vec2 id = floor(cell);
	vec2 f = abs(fract(cell) - 0.5);
	float roof = 0.42 + 0.22 * hash21(vec2(floor(cell.x * 0.25), 3.0));
	float front = smoothstep(0.02, 0.07, up) * (1.0 - smoothstep(roof, roof + 0.03, up));
	float pane = (1.0 - smoothstep(0.24, 0.32, f.x)) * (1.0 - smoothstep(0.30, 0.38, f.y));
	vec3 lit = mix(vec3(1.0, 0.62, 0.28), vec3(0.75, 0.86, 1.0), step(0.75, hash21(id + 9.0))) * step(0.58, hash21(id)) * lamp_power * grid_on;
	vec3 wall = mix(sky_low.rgb * 0.35, lit * 0.30, pane);
	vec3 seen = mix(sky_mirror(v, n), wall, front);
	return seen + vec3(1.0, 0.80, 0.55) * smoothstep(0.985, 0.999, sin(cell.x * 0.9)) * smoothstep(0.30, 0.42, up) * (1.0 - smoothstep(0.50, 0.62, up)) * lamp_power * 0.35 * grid_on;
}

vec3 unpack(vec3 texel, float strength) {
	vec2 xy = (texel.xy * 2.0 - 1.0) * strength;
	return vec3(xy, sqrt(max(0.05, 1.0 - dot(xy, xy))));
}
