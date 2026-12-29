// Real surfaces (leather, nylon, mesh and so on) wrapped around the gear at true size, and stitching.
// Include after surface.gdshaderinc. The pictures come from tools/players/materials.py.

// Red and green hold the bumps, blue the shine and alpha the shading. One half is average.
uniform sampler2D surface : repeat_enable, filter_linear_mipmap_anisotropic, hint_default_white;
// How wide one repeat of the picture is, in metres.
uniform float surface_size = 0.15;
// 0 leaves the part smooth and 1 is as bumpy as the real thing.
uniform float surface_strength = 0.0;

// spot is where the point sits on the body at rest. Tilts the normal and returns (roughness change, brightness).
vec2 cover(inout vec3 normal, vec3 view_position, vec3 spot) {
	if (surface_strength <= 0.0) {
		return vec2(0.0, 1.0);
	}
	vec3 across = dFdx(spot) * 1000.0;
	vec3 down = dFdy(spot) * 1000.0;
	// Seen from the side, the front and above, blended by which way the surface faces.
	vec3 facing = abs(cross(across, down));
	facing = pow(facing / max(max(facing.x, max(facing.y, facing.z)), 1e-9), vec3(4.0));
	facing /= facing.x + facing.y + facing.z;
	vec3 uvw = spot / surface_size;
	vec4 from_side = texture(surface, uvw.zy);
	vec4 from_top = texture(surface, uvw.xz);
	vec4 from_front = texture(surface, uvw.xy);
	vec2 a = (from_side.xy * 2.0 - 1.0) * facing.x;
	vec2 b = (from_top.xy * 2.0 - 1.0) * facing.y;
	vec2 c = (from_front.xy * 2.0 - 1.0) * facing.z;
	vec3 slope = surface_strength * vec3(-b.x - c.x, a.y + c.y, b.y - a.x);
	normal = slant(normal, view_position, dot(slope, across), dot(slope, down));
	vec2 rest = from_side.ba * facing.x + from_top.ba * facing.y + from_front.ba * facing.z;
	return vec2(rest.x - 0.5, rest.y * 2.0);
}

// A row of thread. off is the distance from the line and along the distance down it, both in metres.
float stitch(float off, float along) {
	float blur = fwidth(off);
	float thread = 1.0 - smoothstep(0.0007, 0.0007 + max(blur, 0.0002), abs(off));
	float step_size = fwidth(along) / 0.0065;
	float dash = smoothstep(0.36, 0.30, abs(fract(along / 0.0065) - 0.5));
	return thread * mix(dash, 0.65, smoothstep(0.25, 0.7, step_size)) * min(1.0, 0.0014 / max(blur, 1e-5));
}