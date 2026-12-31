shader_type sky;
// From noon to midnight, with a little cloud and the glow of the city on the horizon.
uniform vec3 low : source_color = vec3(0.05, 0.06, 0.09);
uniform vec3 high : source_color = vec3(0.01, 0.015, 0.03);
uniform vec3 sun_color : source_color = vec3(1.0);
uniform vec3 sun_dir = vec3(0.0, 1.0, 0.0);
uniform float stars = 1.0;
uniform float cover = 0.0;
uniform sampler2D noise : filter_linear, repeat_enable;

void sky() {
	vec3 d = EYEDIR;
	float up = max(d.y, 0.0);
	vec3 color = mix(low, high, pow(smoothstep(0.0, 0.75, up), 0.6));
	vec2 p = d.xz / (up + 0.16);
	float cloud = texture(noise, p * 0.045).r * 0.65 + texture(noise, p * 0.13 + 0.3).g * 0.35;
	cloud = smoothstep(0.46 - 0.42 * cover, 0.72 - 0.34 * cover, cloud) * smoothstep(0.02, 0.28, up);
	float near = max(dot(d, sun_dir), 0.0);
	color += sun_color * (pow(near, 6.0) * 0.16 + pow(near, 90.0) * 0.4);
	color = mix(color, mix(low * 1.25, sun_color * 0.75 + low * 0.3, 0.35 + 0.4 * pow(near, 3.0)), cloud * (0.72 + 0.2 * cover));
	color += sun_color * smoothstep(0.99945, 0.9997, near) * 6.0 * (1.0 - cloud * 0.8) * (1.0 - cover);
	vec2 cell = floor(p * 90.0);
	float twinkle = fract(sin(dot(cell, vec2(12.99, 78.23))) * 43758.5);
	color += vec3(0.8, 0.9, 1.0) * step(0.9965, twinkle) * smoothstep(0.2, 0.6, up) * stars * (1.0 - cloud) * length(fract(p * 90.0) - 0.5) * 0.7;
	COLOR = color;
}
