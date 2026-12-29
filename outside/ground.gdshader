shader_type spatial;
// The land around the arena on one big sheet: plaza, street, grass, water, and the snow or rain on top.
// The water shapes must match Exterior._is_water().

uniform sampler2D grain : repeat_enable, filter_linear_mipmap_anisotropic, hint_default_white;
uniform float plaza_front = 60.0;
uniform vec3 land : source_color = vec3(0.16, 0.24, 0.09);
uniform vec3 paving : source_color = vec3(0.42, 0.41, 0.40);
uniform vec3 accent : source_color = vec3(0.1, 0.2, 0.5);
uniform vec3 water_color : source_color = vec3(0.05, 0.10, 0.14);
// 0 none, 1 harbour, 2 river, 3 lake, 4 inlet
uniform int water = 0;
uniform float frozen = 0.0;
uniform float snow = 0.0;
uniform float wet = 0.0;
uniform float raining = 0.0;
uniform float wind = 0.3;

varying vec3 world;

float edge(float d) {
	float w = max(fwidth(d), 0.01);
	return 1.0 - smoothstep(-w, w, d);
}

// Negative in the water.
float shore(vec2 p) {
	if (water == 1) {
		return max(-(p.y + 330.0), min(p.y + 105.0, 108.0 - p.x));
	}
	if (water == 2) {
		float bend = sin(p.x * 0.006) * 26.0;
		return max(p.y + 112.0 - bend, -(p.y + 185.0 - bend));
	}
	if (water == 3) {
		return max(115.0 - p.x - p.y * 0.15, p.y - 60.0);
	}
	if (water == 4) {
		return max(p.y + 135.0 + sin(p.x * 0.01) * 14.0, -(p.y + 620.0));
	}
	return 1.0;
}

float line(float x, float at, float width) {
	return edge(abs(x - at) - width * 0.5);
}

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = world.xz;
	float fine = texture(grain, p * 0.21).r;
	float broad = texture(grain, p * 0.013).r;
	float away = length(world - CAMERA_POSITION_WORLD);
	float near = 1.0 - smoothstep(60.0, 180.0, away);
	float s = shore(p);

	vec3 color = land * mix(0.7, 1.25, fine * 0.5 + broad * 0.5);
	float rough = 0.95;
	float hard = 0.0;
	// Pavement around the building and the street in front.
	float plaza = edge(max(abs(p.x) - 74.0, max(-p.y - 62.0, p.y - plaza_front - 30.0)));
	vec2 tile = abs(fract(p / 1.6 + 0.5) - 0.5) * 1.6;
	float joints = (1.0 - smoothstep(0.02, 0.05, min(tile.x, tile.y))) * near;
	vec3 stone = paving * mix(0.78, 1.12, fine) * (1.0 - joints * 0.35);
	// Bands in the team's colour lead to the doors.
	float bands = edge(abs(abs(p.x) - 9.0) - 0.7) * edge(-(p.y - plaza_front + 8.0));
	stone = mix(stone, accent * 0.7, bands * 0.8);
	color = mix(color, stone, plaza);
	hard = max(hard, plaza);
	float road_middle = plaza_front + 40.0;
	float road = edge(abs(p.y - road_middle) - 8.0);
	vec3 tar = vec3(0.045, 0.047, 0.052) * mix(0.75, 1.3, fine);
	tar = mix(tar, vec3(0.62, 0.52, 0.18), line(abs(p.y - road_middle), 0.25, 0.14));
	tar = mix(tar, vec3(0.55), line(abs(p.y - road_middle), 4.0, 0.13) * step(0.5, fract(p.x / 9.0)));
	color = mix(color, tar, road);
	hard = max(hard, road);
	float curb = max(line(p.y, road_middle - 8.2, 0.4), line(p.y, road_middle + 8.2, 0.4));
	color = mix(color, vec3(0.45), curb);
	// Streets of the town further away.
	float grid = max(edge(abs(fract(p.x / 74.0) - 0.5) * 74.0 - 5.0), edge(abs(fract((p.y + 20.0) / 62.0) - 0.5) * 62.0 - 5.0));
	float town = (1.0 - smoothstep(260.0, 460.0, length(p))) * step(p.y, -62.0);
	color = mix(color, tar, grid * town * (1.0 - plaza));
	hard = max(hard, grid * town);

	// Lying snow, worn away where people walk and drive.
	float tracks = smoothstep(0.35, 0.75, texture(grain, vec2(p.x * 0.012, p.y * 0.16)).r);
	float cleared = max(road * mix(0.8, 1.2, tracks), plaza * mix(0.35, 0.95, smoothstep(0.35, 0.65, texture(grain, p * 0.035).r)));
	float white = smoothstep(0.0, 0.35, snow - cleared * 0.75 + (broad - 0.5) * 0.35) * step(0.01, snow);
	color = mix(color, vec3(0.72, 0.77, 0.84) * mix(0.85, 1.05, fine), white);

	// Wet ground, with puddles on the hard parts.
	float puddle = smoothstep(0.50, 0.62, texture(grain, p * 0.045).r + wet * 0.22) * hard;
	float shine = wet * mix(0.3, 1.0, puddle) * (1.0 - white);
	color *= mix(1.0, 0.45, wet * (1.0 - white));
	rough = mix(rough, 0.05, shine * mix(0.45, 1.0, hard));
	vec3 bump = vec3(0.0);
	if (raining > 0.0) {
		vec2 cell = floor(p * 1.7);
		vec2 q = fract(p * 1.7) - 0.5;
		float when = fract(TIME * 1.4 + fract(sin(dot(cell, vec2(12.98, 78.2))) * 4375.5));
		float ring = sin((length(q) - when * 0.5) * 40.0) * smoothstep(0.08, 0.0, abs(length(q) - when * 0.5)) * (1.0 - when);
		bump.xy = normalize(q + 0.0001) * ring * 0.25 * near * shine * raining;
	}

	if (s < 0.0) {
		float ice = smoothstep(0.2, 0.6, frozen);
		vec2 flow = vec2(TIME * 0.05 * (0.4 + wind), TIME * 0.03);
		vec2 ripple = vec2(texture(grain, p * vec2(0.05, 0.11) + flow).r, texture(grain, p * vec2(0.06, 0.13) - flow.yx).r) - 0.5;
		bump.xy = ripple * mix(0.35, 0.05, smoothstep(40.0, 500.0, away)) * (0.4 + wind) * (1.0 - ice);
		color = mix(water_color * 0.55, vec3(0.62, 0.70, 0.78) * mix(0.8, 1.05, broad), ice);
		rough = mix(0.06, 0.6, ice);
	} else if (s < 3.0 && water > 0) {
		color = mix(vec3(0.30, 0.30, 0.29) * mix(0.7, 1.1, fine), vec3(0.75, 0.79, 0.85), white);
	}
	ALBEDO = color;
	ROUGHNESS = rough;
	SPECULAR = 0.5;
	vec3 n = normalize(vec3(bump.x, 1.0, bump.y));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
}