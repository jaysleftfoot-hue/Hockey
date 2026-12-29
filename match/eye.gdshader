shader_type spatial;
// An eye: a picture of one, dyed, with the wet front catching the light and the lid's shadow over the top.

uniform sampler2D picture : source_color, filter_linear_mipmap_anisotropic;
// How much of the picture's colour is left, and what the iris is dyed.
uniform float strength = 0.7;
uniform vec3 dye = vec3(1.0);

void fragment() {
	vec3 look = texture(picture, UV).rgb;
	// Both eyes are in the picture, each with its iris in the middle.
	float from = min(distance(UV, vec2(0.7055, 0.2950)), distance(UV, vec2(0.2910, 0.7010)));
	float iris = smoothstep(0.121, 0.108, from);
	float grey = dot(look, vec3(0.3, 0.55, 0.15));
	vec3 white = mix(vec3(grey), look, 0.55) * vec3(0.98, 0.95, 0.93);
	vec3 colored = mix(vec3(grey), look, strength) * dye;
	// A dark ring round the iris, and a brighter side away from the light.
	colored *= mix(0.80, 0.30, smoothstep(0.088, 0.115, from));
	ALBEDO = mix(white, colored, iris) * mix(0.30, 1.0, sqrt(clamp(COLOR.r, 0.0, 1.0)));
	ROUGHNESS = 0.06;
	SPECULAR = 0.55;
	// What an eye mirrors: the lamps overhead, as a small bright window near the top, and a faint one below.
	vec3 mirrored = reflect(-VIEW, NORMAL);
	float window = smoothstep(0.955, 0.975, dot(mirrored, normalize(vec3(-0.30, 0.42, 0.86)))) + 0.10 * smoothstep(0.93, 0.97, dot(mirrored, normalize(vec3(0.30, -0.25, 0.92))));
	EMISSION = vec3(0.62, 0.66, 0.70) * window * mix(0.35, 1.0, iris);
}