// Shared by the player shaders. The model stores where each point sits on the body in its UVs
// (see tools/players/build_players.py), so detail can be placed by real-world position.

// Soft tileable noise, used for creases, pores and scuffs.
uniform sampler2D grain : repeat_enable, filter_linear_mipmap_anisotropic, hint_default_white;

// Tilts a normal by how much the surface rises, in millimetres, from this pixel to the next one across and down.
vec3 slant(vec3 normal, vec3 view_position, float rise_x, float rise_y) {
	// Worked out in millimetres so tiny close-up differences do not round to nothing.
	vec3 across = dFdx(view_position) * 1000.0;
	vec3 down = dFdy(view_position) * 1000.0;
	vec3 a = cross(down, normal);
	vec3 b = cross(normal, across);
	float area = dot(across, a);
	// Limit the steepness so jumps between two parts of the pattern do not sparkle.
	float limit = 0.7 * max(length(across), length(down));
	vec3 slope = sign(area) * (clamp(rise_x, -limit, limit) * a + clamp(rise_y, -limit, limit) * b);
	vec3 tilted = abs(area) * normal - slope;
	float size = length(tilted);
	return size > 1e-6 ? tilted / size : normal;
}

// Tilts a normal as if the surface were raised by height metres.
vec3 raise(vec3 normal, vec3 view_position, float height) {
	return slant(normal, view_position, dFdx(height) * 1000.0, dFdy(height) * 1000.0);
}

// 1 between low and high with smooth edges.
float band(float value, float low, float high) {
	// The cap stops stripes smearing where the value jumps, such as from the body to a sleeve.
	float w = min(fwidth(value) + 0.0005, 0.5 * (high - low));
	return smoothstep(low - w, low + w, value) * (1.0 - smoothstep(high - w, high + w, value));
}

// Baked soft shading, brightened so it doesn't turn creases black.
float occlusion(float baked) {
	return mix(0.35, 1.0, sqrt(clamp(baked, 0.0, 1.0)));
}
