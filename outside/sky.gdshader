shader_type sky;
// Clear, cloudy and overcast skies from noon to midnight.

uniform vec3 top_color = vec3(0.10, 0.25, 0.60);
uniform vec3 low_color = vec3(0.50, 0.62, 0.78);
uniform vec3 glow_color = vec3(1.0, 0.5, 0.2);
uniform vec3 cloud_light = vec3(0.9);
uniform vec3 cloud_dark = vec3(0.35);
uniform vec3 sun_direction = vec3(0.0, 0.2, -1.0);
uniform float cover = 0.3;
uniform float stars = 0.0;
uniform float aurora = 0.0;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap, hint_default_white;

float hash(vec3 p) {
	return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453);
}

void sky() {
	vec3 dir = EYEDIR;
	float high = max(dir.y, 0.0);
	vec3 color = mix(low_color, top_color, pow(high, 0.45));
	float toward = max(dot(dir, normalize(sun_direction)), 0.0);
	color += glow_color * (pow(toward, 5.0) * 0.45 * (1.0 - high) + pow(toward, 60.0) * 0.6);
	color += glow_color * 0.22 * exp(-high * 9.0);
	if (sun_direction.y > 0.0) {
		color += glow_color * 12.0 * smoothstep(0.9993, 0.9997, toward) * (1.0 - cover);
	}
	vec3 cell = floor(dir * 190.0);
	float star = step(0.9975, hash(cell)) * smoothstep(0.45, 0.1, length(fract(dir * 190.0) - 0.5));
	color += vec3(0.9, 0.95, 1.0) * star * stars * smoothstep(0.03, 0.25, high) * (0.3 + hash(cell + 3.0));
	if (aurora > 0.0) {
		float across = dir.x / max(high + 0.12, 0.12);
		float bend = texture(grain, vec2(across * 0.05, 0.3)).r * 0.5 + texture(grain, vec2(across * 0.013, 0.7)).r;
		float base = 0.10 + bend * 0.32;
		float curtain = smoothstep(base, base + 0.02, high) * exp(-(high - base) * 6.5);
		curtain *= 0.45 + 0.75 * texture(grain, vec2(across * 0.35, high * 0.05)).r;
		color += mix(vec3(0.05, 0.85, 0.38), vec3(0.45, 0.18, 0.75), smoothstep(0.0, 0.35, high - base)) * curtain * aurora * smoothstep(0.2, -0.3, dir.z);
	}
	if (dir.y > 0.0) {
		vec2 p = dir.xz / (dir.y + 0.16);
		float n = texture(grain, p * 0.055).r * 0.55 + texture(grain, p * 0.14 + 0.3).r * 0.30 + texture(grain, p * 0.37 + 0.6).r * 0.15;
		float threshold = mix(0.68, 0.22, cover);
		float cloud = smoothstep(threshold, threshold + 0.16, n) * smoothstep(0.0, 0.08, dir.y);
		cloud = max(cloud, smoothstep(0.85, 1.0, cover) * 0.92);
		vec3 lit = mix(cloud_light, cloud_dark, smoothstep(threshold, threshold + 0.34, n));
		lit += glow_color * pow(toward, 4.0) * 0.5 * (1.0 - cover * 0.8);
		color = mix(color, lit, cloud);
	}
	COLOR = color;
}