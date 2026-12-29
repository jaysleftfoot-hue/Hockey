shader_type spatial;
render_mode unshaded, shadows_disabled;
// Fans in the stands. Lit by a simple formula because the arena lights only cover the ice.
// Each fan's custom data is shirt colour (rgb) and a random number (a). Vertex red marks the head.

uniform float brightness = 0.34;
uniform vec3 light_tint = vec3(1.0);
// 0 = sitting and watching, 1 = everyone up and jumping.
uniform float excitement : hint_range(0.0, 1.0) = 0.0;

varying vec3 shade_color;

void vertex() {
	vec3 shirt = INSTANCE_CUSTOM.rgb;
	float luck = INSTANCE_CUSTOM.a;
	vec3 tones[4] = vec3[](vec3(0.72, 0.48, 0.35), vec3(0.62, 0.39, 0.27), vec3(0.42, 0.25, 0.16), vec3(0.24, 0.14, 0.09));
	vec3 skin = tones[int(fract(luck * 7.31) * 3.99)];
	vec3 hair = mix(vec3(0.03, 0.02, 0.015), vec3(0.30, 0.19, 0.09), step(0.7, fract(luck * 13.7)));
	vec3 head = mix(skin, hair, step(1.13, VERTEX.y) + step(0.04, -VERTEX.z) * step(0.96, VERTEX.y));
	vec3 color = mix(shirt, head, step(0.5, COLOR.r));

	// Fans face +z, towards the ice, where the light comes from.
	float facing = 0.45 + 0.4 * max(NORMAL.z, 0.0) + 0.3 * max(NORMAL.y, 0.0);
	shade_color = color * facing * mix(0.7, 1.15, fract(luck * 3.7));

	float eager = excitement * step(0.12, fract(luck * 5.3));
	VERTEX.y += eager * (0.28 + 0.16 * abs(sin(TIME * (6.0 + 2.0 * luck) + luck * 40.0)));
	VERTEX.x += 0.02 * sin(TIME * (0.6 + luck) + luck * 50.0) * smoothstep(0.3, 1.2, VERTEX.y);
}

void fragment() {
	ALBEDO = shade_color * brightness * light_tint;
}
