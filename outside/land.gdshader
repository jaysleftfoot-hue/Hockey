shader_type spatial;
// Hills and mountains in the distance.

uniform sampler2D grain : repeat_enable, filter_linear_mipmap_anisotropic, hint_default_white;
uniform vec3 land : source_color = vec3(0.16, 0.24, 0.09);
uniform vec3 forest_color : source_color = vec3(0.04, 0.08, 0.04);
uniform vec3 rock : source_color = vec3(0.22, 0.20, 0.19);
uniform float forest = 0.5;
// Snow lies above this height.
uniform float snow_line = 100000.0;

varying vec3 world;
varying vec3 slope;

void vertex() {
	world = VERTEX;
	slope = NORMAL;
}

void fragment() {
	float broad = texture(grain, world.xz * 0.0011).r;
	float fine = texture(grain, world.xz * 0.009 + world.yy * 0.004).r;
	float trees = smoothstep(0.62, 0.38, fine) * smoothstep(1.0 - forest, 1.15 - forest, broad + 0.25);
	vec3 color = mix(land * mix(0.75, 1.2, broad), forest_color * mix(0.7, 1.4, fine), clamp(trees + forest * 0.55, 0.0, 1.0));
	float steep = smoothstep(0.86, 0.62, slope.y + (fine - 0.5) * 0.25);
	color = mix(color, rock * mix(0.6, 1.3, fine), steep * 0.85);
	float white = smoothstep(-60.0, 90.0, world.y - snow_line + (fine - 0.5) * 160.0) * (1.0 - steep * 0.55) * mix(1.0, 0.65, trees);
	ALBEDO = mix(color, vec3(0.70, 0.76, 0.85), white);
	ROUGHNESS = 1.0;
	SPECULAR = 0.1;
}