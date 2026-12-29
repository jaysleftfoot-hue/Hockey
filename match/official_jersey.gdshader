shader_type spatial;
// The officials' shirt: black and white stripes down the body and the sleeves, a black yoke, collar and cuffs, a number on
// the back and the sleeves, and orange armbands for referees.

render_mode cull_disabled;

#include "surface.gdshaderinc"
#include "material.gdshaderinc"

uniform bool is_referee = false;
uniform vec3 white : source_color = vec3(0.86, 0.87, 0.88);
uniform vec3 black : source_color = vec3(0.022, 0.022, 0.026);
uniform vec3 armband : source_color = vec3(0.93, 0.23, 0.03);
uniform vec3 piping : source_color = vec3(0.42, 0.43, 0.45);
// White lettering on a clear background.
uniform sampler2D back_print : filter_linear_mipmap_anisotropic, repeat_disable, hint_default_transparent;

// How wide a stripe is, in metres.
const float STRIPE = 0.050;

// 1 on the white stripes. Far away they blend to grey instead of flickering.
float stripes(float along) {
	float t = abs(fract(along / (2.0 * STRIPE)) - 0.5) * 2.0;
	float w = min(fwidth(along) / STRIPE, 1.0);
	return mix(smoothstep(0.5 - w * 0.5 - 0.01, 0.5 + w * 0.5 + 0.01, t), 0.5, smoothstep(0.6, 1.0, w));
}

float number_at(vec2 spot, vec2 from, vec2 to) {
	vec2 uv = (spot - from) / (to - from);
	bool inside = all(greaterThanEqual(uv, vec2(0.0))) && all(lessThanEqual(uv, vec2(1.0)));
	vec4 ink = texture(back_print, mix(vec2(0.08, 0.2), vec2(0.92, 0.95), clamp(uv, 0.0, 1.0)));
	return inside ? ink.r * ink.a : 0.0;
}

float box(vec2 spot, vec2 middle, vec2 half_size) {
	vec2 off = abs(spot - middle) - half_size;
	return 1.0 - smoothstep(0.0, 0.002 + fwidth(spot.x), max(off.x, off.y));
}

void fragment() {
	float side = UV.x;
	float height = 1.0 - UV.y;
	float sleeve = UV2.x;
	float depth = 1.0 - UV2.y;
	bool on_body = sleeve < 0.001;
	bool crumpled = !FRONT_FACING && height > 0.97 && height < 1.45;
	if (crumpled) {
		NORMAL = -NORMAL;
	}
	// How far round the arm from its outside.
	float outside = abs(side) - 0.205 + height - 1.5;
	float round_arm = atan(depth, outside) * 0.080;
	vec3 color = mix(black, white, stripes(on_body ? side : round_arm));

	float edge = height - 1.528 + 0.20 * abs(side);
	float yoke = on_body ? smoothstep(0.0, 0.002, edge) : 1.0 - smoothstep(0.038, 0.042, sleeve);
	float pipe = on_body ? band(edge, -0.006, 0.0) : band(sleeve, 0.040, 0.050);
	color = mix(color, black, yoke);
	color = mix(color, piping, pipe);
	color = mix(color, black, on_body ? 0.0 : smoothstep(0.925, 0.93, sleeve));

	float ink = 0.0;
	float patch_on = 0.0;
	if (on_body) {
		if (depth > 0.0) {
			patch_on = box(vec2(side, height), vec2(0.0, 1.330), vec2(0.105, 0.085));
			ink = number_at(vec2(side, height), vec2(0.088, 1.400), vec2(-0.088, 1.260));
		} else {
			// A plain league shield on the chest.
			vec2 spot = vec2(side - 0.085, height - 1.375);
			float half_width = 0.030 * (spot.y > -0.008 ? 1.0 : sqrt(max(1.0 - pow((spot.y + 0.008) / 0.034, 2.0), 0.0)));
			float shield = step(spot.y, 0.032) * step(-0.042, spot.y);
			float across = abs(spot.x) - half_width;
			color = mix(color, black, shield * (1.0 - smoothstep(0.0, 0.002, across)));
			color = mix(color, piping * 1.8, shield * (1.0 - smoothstep(-0.007, -0.005, across)) * step(spot.y, 0.027));
			color = mix(color, black, shield * step(across, -0.006) * band(spot.y - spot.x * 0.6, -0.010, 0.004));
		}
	} else if (outside > 0.0) {
		float along = depth * sign(side);
		patch_on = box(vec2(along, sleeve * 0.57), vec2(0.010, 0.130), vec2(0.045, 0.045));
		ink = number_at(vec2(along, sleeve * 0.57), vec2(-0.027, 0.094), vec2(0.047, 0.166));
	}
	color = mix(color, black, patch_on);
	color = mix(color, white, ink);
	float arm = is_referee && !on_body ? band(sleeve, 0.375, 0.525) : 0.0;
	color = mix(color, armband, arm);

	vec2 fold = on_body ? vec2(side * 1.9 + height * 0.55 + sign(depth) * 0.31, height * 0.75) : vec2(depth * 0.9, sleeve * 1.9 + side);
	float crease = texture(grain, fold).r;
	NORMAL = raise(NORMAL, VERTEX, crease * 0.003 + arm * 0.0012 + (patch_on + ink) * 0.0005);
	vec2 real = cover(NORMAL, VERTEX, vec3(side, height, depth));
	ALBEDO = color * mix(1.0, real.y, 0.6) * occlusion(COLOR.r) * mix(0.96, 1.03, crease) * (FRONT_FACING || crumpled ? 1.0 : 0.25);
	ROUGHNESS = 0.82;
	SPECULAR = 0.35;
	RIM = 0.25;
	RIM_TINT = 0.7;
}
