shader_type spatial;
render_mode cull_disabled;
// Trees. Vertex red is 1 for leaves and 0 for wood; green is how far a part sways. The leaf colour comes per tree.

uniform sampler2D grain : repeat_enable, filter_linear_mipmap, hint_default_white;
uniform float snow = 0.0;
uniform float wind = 0.3;

varying float leafy;
varying float whole;
varying vec3 spot;
varying vec3 tint;
varying vec3 facing;

void vertex() {
	leafy = COLOR.r;
	whole = COLOR.b;
	tint = INSTANCE_CUSTOM.rgb;
	spot = VERTEX + vec3(INSTANCE_CUSTOM.a * 17.0);
	facing = NORMAL;
	float sway = sin(TIME * (1.1 + wind * 2.0) + INSTANCE_CUSTOM.a * 40.0 + VERTEX.y * 0.5);
	VERTEX.x += sway * wind * COLOR.g * 0.35 + wind * COLOR.g * 0.25;
}

void fragment() {
	float rough = texture(grain, spot.xy * 0.33 + spot.zz * 0.21).r;
	float fine = texture(grain, spot.zy * 0.9 + spot.xx * 0.4).r;
	if (leafy > 0.5) {
		// Ragged edges, so simple shapes look like foliage.
		if (whole < 0.5 && abs(dot(normalize(NORMAL), VIEW)) * 1.5 + 0.12 < fine) {
			discard;
		}
		ALBEDO = tint * mix(0.45, 1.35, fine) * mix(0.8, 1.15, rough);
		float lies = smoothstep(0.1, 0.7, facing.y + (rough - 0.5) * 0.8) * snow;
		ALBEDO = mix(ALBEDO, vec3(0.72, 0.77, 0.84), clamp(lies * 1.1, 0.0, 0.9));
		BACKLIGHT = tint * 0.25;
	} else {
		ALBEDO = vec3(0.075, 0.055, 0.042) * mix(0.6, 1.5, fine);
		ALBEDO = mix(ALBEDO, vec3(0.72, 0.77, 0.84), smoothstep(0.55, 0.9, facing.y) * snow * 0.8);
	}
	ROUGHNESS = 0.95;
	SPECULAR = 0.15;
}