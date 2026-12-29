shader_type spatial;
render_mode cull_disabled;
// See-through white mesh. UVs are in metres.

const float SPACING = 0.08;
const float CORD = 0.01;

// Where the puck hit the mesh, in the space of the rink, and how far it is pushed out there, in metres.
uniform vec3 hit;
uniform float depth = 0.0;

void vertex() {
	vec2 loose = UV2 * (1.0 - UV2) * 4.0;
	float gap = distance(VERTEX, hit);
	VERTEX += NORMAL * depth * min(loose.x * loose.y * 1.6, 1.0) * (0.25 + 0.75 * exp(-gap * gap * 5.0));
}

void fragment() {
	vec2 cell = abs(fract(UV / SPACING) - 0.5) * SPACING;
	vec2 w = fwidth(UV);
	vec2 cord = smoothstep(SPACING * 0.5 - CORD - w, vec2(SPACING * 0.5), cell);
	ALBEDO = vec3(0.95);
	ROUGHNESS = 0.9;
	ALPHA = max(max(cord.x, cord.y), 0.15);
}
