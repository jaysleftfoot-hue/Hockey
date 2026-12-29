shader_type spatial;
// Locks of hair: strands cut out of a picture and dyed any colour. Blended, so that ends and loose strands are soft. The
// model stores the locks from the skin outwards, which is the order to draw them in. They keep their distance, or the rink's
// glass behind the player would be painted over them.
render_mode cull_disabled, depth_draw_always;

#include "hairline.gdshaderinc"

uniform sampler2D picture : source_color, repeat_disable, filter_linear_mipmap_anisotropic;
uniform vec3 color : source_color = vec3(0.1, 0.07, 0.05);
// How bright the picture is on average, so the dye comes out right.
uniform float level = 0.24;
// How grey it has gone, and how wet it is.
uniform float grey = 0.0;
uniform float wet = 0.0;

varying flat float own;
varying vec3 strand;
// How near the hairline a lock grows: there it is only some loose strands.
varying flat float sparse;

void vertex() {
	own = COLOR.g;
	// Locks know where they grow, so that a receding hairline can do without some.
	float above = above_hairline(COLOR.b, vec2(UV2.x, 1.0 - UV2.y));
	sparse = smoothstep(0.016, 0.000, above);
	if (above < 0.009 * own - 0.004) {
		VERTEX = vec3(0.0);
	}
}

void fragment() {
	vec4 strands = texture(picture, UV);
	float light = clamp(strands.g / level, 0.25, 2.2);
	strand = BINORMAL;
	// Light falls on the hair as a whole, also on locks seen from behind.
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
	// Lighter towards the tips, where the sun got to it.
	vec3 dye = color * mix(0.86, 1.16, fract(own * 7.3)) * mix(vec3(1.16, 1.12, 1.06), vec3(0.74, 0.72, 0.72), clamp(UV.y * 1.2 - 0.1, 0.0, 1.0));
	dye = mix(dye, vec3(0.33, 0.305, 0.275), clamp(grey * mix(0.75, 1.25, fract(own * 3.7)), 0.0, 0.8)) * mix(1.0, 0.55, wet);
	ALBEDO = dye * light * mix(0.22, 1.0, clamp(COLOR.r, 0.0, 1.0));
	// Far away the strands run together, and would otherwise thin out.
	float far = clamp(fwidth(UV.x) * 1024.0 / 8.0 - 0.25, 0.0, 1.0);
	float kept = smoothstep(-0.25, 0.10, strands.g / level * 0.5 - sparse * 0.75);
	ALPHA = clamp(strands.a * mix(1.35, 1.8, far), 0.0, 1.0) * mix(1.0, kept, sparse);
	if (ALPHA < 0.12) {
		discard;
	}
	ROUGHNESS = mix(0.62, 0.38, wet);
	SPECULAR = 0.12;
	AO = mix(0.35, 1.0, clamp(COLOR.r, 0.0, 1.0));
	AO_LIGHT_AFFECT = 0.5;
}

// Hair shines in bands across the strands rather than in spots.
void light() {
	float facing = dot(NORMAL, LIGHT);
	DIFFUSE_LIGHT += clamp((facing + 0.25) / 1.25, 0.0, 1.0) * ATTENUATION * LIGHT_COLOR / PI;
	vec3 along = normalize(strand + NORMAL * (fract(own * 5.3) - 0.5) * 0.35);
	vec3 middle = normalize(LIGHT + VIEW);
	float across = dot(along, middle);
	float band = pow(max(1.0 - across * across, 0.0), mix(28.0, 90.0, wet)) * smoothstep(-0.1, 0.5, facing);
	SPECULAR_LIGHT += band * mix(0.07, 0.36, wet) * (0.03 + sqrt(ALBEDO) * 0.55) * ATTENUATION * LIGHT_COLOR;
}