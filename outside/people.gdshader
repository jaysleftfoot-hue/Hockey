shader_type spatial;
render_mode cull_disabled;
// People walking to the doors. Custom data is coat colour and a random number.

uniform float walk = 26.0;

varying vec3 tint;

void vertex() {
	float luck = INSTANCE_CUSTOM.a;
	float pace = 1.1 + 0.5 * luck;
	float step_time = TIME * pace * 5.2 + luck * 50.0;
	// COLOR red marks heads, green legs (left 1, right 0.5).
	tint = COLOR.b > 0.5 ? mix(vec3(0.05, 0.035, 0.03), INSTANCE_CUSTOM.rgb, step(0.6, fract(luck * 13.0))) : COLOR.r > 0.5 ? vec3(0.38, 0.24, 0.17) * mix(0.5, 1.3, fract(luck * 7.0)) : (COLOR.g > 0.1 ? vec3(0.03, 0.035, 0.05) : INSTANCE_CUSTOM.rgb);
	if (COLOR.g > 0.1) {
		VERTEX.z += sin(step_time + (COLOR.g > 0.7 ? 0.0 : PI)) * 0.28 * (0.85 - VERTEX.y);
	}
	VERTEX.y += abs(sin(step_time)) * 0.03;
	VERTEX.z -= mod(TIME * pace + luck * walk, walk);
}

void fragment() {
	ALBEDO = tint;
	ROUGHNESS = 0.9;
}