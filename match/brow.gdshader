shader_type spatial;
// Eyebrows and eyelashes: fine strands from a picture, dyed any colour, blended softly into the skin.
render_mode cull_disabled, depth_draw_never;

uniform sampler2D picture : source_color, filter_linear_mipmap_anisotropic;
uniform vec3 color : source_color = vec3(0.1, 0.07, 0.05);
uniform float thickness = 1.0;

void vertex() {
	// Drawn as if a little nearer, because every face bulges differently and the skin would cover parts of them.
	vec3 seen = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	POSITION = PROJECTION_MATRIX * vec4(seen, 1.0);
	vec4 near = PROJECTION_MATRIX * vec4(seen * (1.0 - 0.0045 / length(seen)), 1.0);
	POSITION.z = near.z / near.w * POSITION.w;
}

void fragment() {
	vec4 strands = texture(picture, UV);
	ALBEDO = color * clamp(dot(strands.rgb, vec3(0.3, 0.6, 0.1)) / 0.10, 0.5, 1.5);
	// Thick ones are fuller, thin ones lose their loose hairs first.
	ALPHA = clamp(pow(strands.a, 1.0 / thickness) * mix(0.55, 1.0, clamp(thickness, 0.0, 1.0)), 0.0, 1.0);
	ROUGHNESS = 0.8;
	SPECULAR = 0.05;
}