shader_type spatial;
// Roads, markings, pavements and alleys, all drawn from the street grid.
#include "res://shaders/city.gdshaderinc"

uniform sampler2D asphalt_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D asphalt_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D paving_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D paving_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;

varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float line(float at, float half_width, float soft) {
	return 1.0 - smoothstep(half_width, half_width + soft, abs(at));
}

// Rings where drops land.
vec2 ripple(vec2 p, float when) {
	vec2 cell = floor(p);
	float id = hash21(cell + 40.0);
	float t = fract(when * 1.4 + id);
	vec2 d = fract(p) - 0.5 - (vec2(id, fract(id * 7.3)) - 0.5) * 0.4;
	float r = length(d);
	float edge = r - t * 0.40;
	return d / max(r, 0.02) * sin(edge * 70.0) * smoothstep(0.07, 0.0, abs(edge)) * (1.0 - t);
}

void fragment() {
	vec2 p = world.xz;
	vec2 b = p - (floor(p / PITCH) + 0.5) * PITCH;
	vec2 a = abs(b);
	float far = max(a.x, a.y);
	float soft = 0.012 + fwidth(p.x) + fwidth(p.y);
	vec3 rough_map = texture(noise, p * 0.021).rgb;
	vec3 grit = texture(noise, p * 0.13).rgb;

	bool road = far > 23.5;
	bool walk = !road && far > 20.0;
	vec3 color = mix(texture(asphalt_a, p * 0.33).rgb, texture(paving_a, p * 0.333).rgb, float(walk));
	vec3 bump = mix(unpack(texture(asphalt_n, p * 0.33).rgb, 1.7), unpack(texture(paving_n, p * 0.333).rgb, 7.0), float(walk));
	color *= walk ? 0.85 : 0.78;
	color *= 0.72 + 0.55 * rough_map.g;

	if (road) {
		bool cross_x = a.x > 23.5;
		bool cross_z = a.y > 23.5;
		if (cross_x != cross_z) {
			float across = cross_x ? 28.0 - a.x : 28.0 - a.y;
			float along = cross_x ? b.y : b.x;
			float side = cross_x ? p.x : p.y;
			float paint = line(across, 0.065, soft) * step(fract(along / 5.0), 0.52) * step(abs(along), 19.0);
			paint = max(paint, line(across - 4.0, 0.05, soft) * step(abs(along), 19.0));
			paint = max(paint, line(abs(along) - 21.6, 1.25, soft) * smoothstep(0.0, 0.08, abs(fract(side / 0.95) - 0.5) - 0.24));
			paint = max(paint, line(abs(along) - 19.5, 0.16, soft));
			paint *= smoothstep(0.30, 0.52, grit.r + rough_map.b * 0.35);
			color = mix(color, vec3(0.62, 0.60, 0.54), paint * 0.75);
			vec2 lid = vec2(across - 2.2, abs(along) - 7.0);
			float hole = length(lid);
			float rim = line(hole - 0.36, 0.025, soft);
			float disc = 1.0 - smoothstep(0.35, 0.36, hole);
			color = mix(color, vec3(0.09, 0.085, 0.08) * (0.7 + 0.6 * step(0.5, fract(lid.x * 9.0)) * step(0.5, fract(lid.y * 9.0))), disc);
			color = mix(color, vec3(0.03), rim);
		}
		// Dirt gathers in the gutter.
		color *= mix(0.55, 1.0, smoothstep(0.0, 0.7, far - 23.5 + 0.1));
	}
	float curb = line(far - 23.38, 0.12, soft);
	color = mix(color, vec3(0.42, 0.41, 0.39) * (0.7 + 0.4 * grit.g), curb * 0.9);
	color *= 1.0 - 0.75 * line(far - 23.53, 0.035, soft);

	vec3 n = normalize(vec3(bump.x, bump.z, -bump.y));
	float puddle = smoothstep(0.56, 0.66, rough_map.r + (grit.b - 0.5) * 0.10 + (road ? 0.05 * smoothstep(24.5, 23.6, far) : 0.0)) * wetness;
	float wet = max(puddle, wetness * (0.45 + 0.35 * rough_map.g));
	n = normalize(mix(n, vec3(0.0, 1.0, 0.0), max(puddle * 0.97, wet * 0.35)));
	if (rain > 0.01 && length(world - CAMERA_POSITION_WORLD) < 22.0) {
		vec2 rings = ripple(p * 3.1, TIME) + ripple(p * 4.7 + 9.0, TIME * 1.2);
		n = normalize(n + vec3(rings.x, 0.0, rings.y) * 0.32 * rain * wet);
	}
	color *= 1.0 - 0.45 * wet;

	vec3 v = normalize(CAMERA_POSITION_WORLD - world);
	float gloss = mix(mix(9.0, 46.0, wet), 420.0, puddle);
	vec3 lamp, shine;
	street_light(world, n, v, gloss, lamp, shine);
	float fresnel = 0.03 + 0.72 * pow(1.0 - max(dot(n, v), 0.0), 5.0);
	// Contact shadow along the foot of the buildings.
	float shade = mix(0.45, 1.0, smoothstep(0.0, 1.1, abs(far - 20.0) + step(far, 20.0) * 0.5));
	ALBEDO = color * shade;
	EMISSION = color * lamp * shade + shine * mix(0.35, 1.0, wet) + sky_mirror(v, n) * fresnel * mix(0.15, 1.0, wet);
	ROUGHNESS = mix(mix(0.92, 0.42, wet), 0.07, puddle);
	SPECULAR = 0.5;
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
}
