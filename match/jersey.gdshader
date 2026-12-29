shader_type spatial;
// Team jersey: knit fabric, stripes, front crest, name and number on the back, numbers on the sleeves.

render_mode cull_disabled;

#include "surface.gdshaderinc"
#include "material.gdshaderinc"

uniform vec3 base_color : source_color = vec3(0.1, 0.2, 0.5);
uniform vec3 stripe_color : source_color = vec3(1.0);
uniform vec3 edge_color : source_color = vec3(1.0, 0.7, 0.1);
uniform vec3 print_color : source_color = vec3(1.0);
uniform vec3 outline_color : source_color = vec3(0.0);
// 0 = one broad band, 1 = three thin stripes, 2 = broad band with coloured shoulders.
uniform int style = 0;
// White lettering on a clear background.
uniform sampler2D back_print : filter_linear_mipmap_anisotropic, repeat_disable, hint_default_transparent;
uniform sampler2D crest : filter_linear_mipmap_anisotropic, repeat_disable, hint_default_transparent;

// The team's own pictures, if it has any: a logo for the front and shoulders, and paint for the whole jersey.
uniform sampler2D logo : source_color, filter_linear_mipmap_anisotropic, repeat_disable, hint_default_transparent;
uniform sampler2D shoulder_logo : source_color, filter_linear_mipmap_anisotropic, repeat_disable, hint_default_transparent;
uniform sampler2D paint : source_color, filter_linear_mipmap_anisotropic, repeat_disable, hint_default_transparent;
uniform bool has_logo = false;
uniform bool has_shoulder_logo = false;
uniform bool has_paint = false;
uniform bool show_front = true;
uniform bool show_shoulders = true;

// The paint file is 2048 across: the front and back side by side, 1248 tall, with the left and right sleeves below, 800 tall.
// On the front and back 1600 pixels are a metre. Sleeves are unrolled with their outside in the middle.
vec4 painted(float side, float height, float sleeve, float depth, bool on_body) {
	float turn = atan(depth, abs(side) - 0.205 + height - 1.5) / TAU;
	bool right = on_body ? depth > 0.0 : side < 0.0;
	float mirror = right ? -1.0 : 1.0;
	vec2 spot = on_body ? vec2(side * mirror * 1600.0 + 512.0, (1.64 - height) * 1600.0) : vec2((0.5 + turn * mirror) * 1024.0, 1248.0 + sleeve * 800.0);
	spot = clamp(spot, vec2(2.0, on_body ? 2.0 : 1250.0), vec2(1022.0, on_body ? 1246.0 : 2046.0));
	// Blur by size on the body, since the pieces do not join up in the file.
	vec2 across = vec2(length(dFdx(vec2(side, height))), length(dFdx(vec2(depth, height)))) * 0.8;
	vec2 down = vec2(length(dFdy(vec2(side, height))), length(dFdy(vec2(depth, height)))) * 0.8;
	return textureGrad(paint, (spot + vec2(right ? 1024.0 : 0.0, 0.0)) / 2048.0, vec2(min(across.x, across.y), 0.0), vec2(0.0, min(down.x, down.y)));
}

// Reads part of a print placed on the body between two corners. Returns (whole print, just the filling).
vec2 print_at(sampler2D image, vec2 spot, vec2 from, vec2 to, vec2 uv_from, vec2 uv_to) {
	vec2 uv = (spot - from) / (to - from);
	vec4 image_color = texture(image, mix(uv_from, uv_to, clamp(uv, 0.0, 1.0)));
	bool inside = all(greaterThanEqual(uv, vec2(0.0))) && all(lessThanEqual(uv, vec2(1.0)));
	return inside ? vec2(image_color.a, image_color.r * image_color.a) : vec2(0.0);
}

// t runs from 0 to 1 across the striped area. Returns (edge, stripe).
vec2 stripes(float t) {
	if (style == 1) {
		return vec2(0.0, max(max(band(t, 0.02, 0.22), band(t, 0.40, 0.60)), band(t, 0.78, 0.98)));
	}
	return vec2(band(t, 0.0, 1.0), band(t, 0.18, 0.82));
}

void fragment() {
	float side = UV.x;
	float height = 1.0 - UV.y;
	float sleeve = UV2.x;
	float depth = 1.0 - UV2.y;
	bool on_body = sleeve < 0.001;
	// The inside only ever shows at the openings. Elsewhere a back face is a tight crease and is lit like the cloth around it.
	bool crumpled = !FRONT_FACING && height > 0.97 && height < 1.45;
	if (crumpled) {
		NORMAL = -NORMAL;
	}

	vec3 color = base_color;
	// The height keeps it off the armpits, where the body turns into sleeve.
	float shoulders = band(height, 1.455 - 0.25 * abs(side), 3.0) * (on_body ? 1.0 : 1.0 - smoothstep(0.128, 0.134, sleeve));
	color = mix(color, stripe_color, style == 2 ? shoulders : 0.0);
	float neck = length(vec2(side, depth * 1.15));
	// The collar dips to a V at the front.
	float dip = depth < 0.0 ? 0.030 * smoothstep(0.055, 0.0, abs(side)) : 0.0;
	float collar = on_body && height > 1.47 ? 1.0 - smoothstep(0.098, 0.101, neck - dip) : 0.0;
	vec2 lines = stripes(on_body ? (height - 0.915) / 0.11 : (sleeve - 0.58) / 0.22);
	color = mix(color, edge_color, max(lines.x, collar));
	color = mix(color, stripe_color, lines.y);

	if (has_paint) {
		vec4 own = painted(side, height, sleeve, depth, on_body);
		color = mix(color, own.rgb, own.a);
	}

	vec2 ink = vec2(0.0);
	float emblem = 0.0;
	if (on_body) {
		ink = depth > 0.0
			? print_at(back_print, vec2(side, height), vec2(0.185, 1.485), vec2(-0.185, 1.045), vec2(0.0), vec2(1.0))
			: (has_logo || !show_front ? vec2(0.0) : print_at(crest, vec2(side, height), vec2(-0.135, 1.43), vec2(0.135, 1.16), vec2(0.0), vec2(1.0)));
		vec2 logo_uv = vec2(side + 0.145, 1.44 - height) / 0.29;
		if (has_logo && show_front && depth < 0.0 && max(abs(logo_uv.x - 0.5), abs(logo_uv.y - 0.5)) < 0.5) {
			vec4 own = texture(logo, logo_uv);
			color = mix(color, own.rgb, own.a);
			emblem = own.a;
		}
	} else if (abs(side) - 0.205 + height - 1.5 > 0.0) {
		// Just the number, on the outside of each upper arm.
		float along = depth * sign(side);
		ink = print_at(back_print, vec2(along, sleeve), vec2(-0.058, 0.25), vec2(0.082, 0.49), vec2(0.08, 0.2), vec2(0.92, 0.95));
	}
	// Small team badges on top of the shoulders.
	vec2 patch_uv = vec2((depth * sign(side) + 0.040) / 0.090, (abs(side) - 0.128) / 0.090);
	if (show_shoulders && height > 1.47 && length(patch_uv - 0.5) < 0.5) {
		vec4 own = texture(shoulder_logo, patch_uv);
		color = has_shoulder_logo ? mix(color, own.rgb, own.a) : mix(color, outline_color, texture(crest, patch_uv).a);
	}
	color = mix(color, outline_color, ink.x);
	color = mix(color, print_color, ink.y);
	// From here on a logo counts as lettering: a smooth, raised patch.
	ink = max(ink, vec2(emblem));

	// Stitched seams: across the shoulders and down the sides.
	float seam = 0.0;
	if (on_body) {
		seam = max(band(height, 1.4585 - 0.25 * abs(side), 1.4610 - 0.25 * abs(side)), band(abs(depth - 0.012), -1.0, 0.0012) * step(height, 1.36));
	}
	seam *= 1.0 - ink.x;
	color *= 1.0 - 0.45 * seam;
	// Thread beside the shoulder seam and round the hem.
	float sewn = on_body ? max(stitch((height - 1.4650 + 0.25 * abs(side)) / 1.03, side), stitch(height - 0.892, side + depth)) * (1.0 - ink.x) : 0.0;
	color = mix(color, mix(color, vec3(0.9), 0.35), sewn);
	// Creases: slanted on the body, wrapped around the arms.
	vec2 fold = on_body ? vec2(side * 1.9 + height * 0.55 + sign(depth) * 0.31, height * 0.75) : vec2(depth * 0.9, sleeve * 1.9 + side);
	float crease = texture(grain, fold).r;
	NORMAL = raise(NORMAL, VERTEX, crease * 0.003 + (ink.x + ink.y) * 0.0006 + collar * 0.002 - seam * 0.0015 + sewn * 0.0004);
	// Lettering is a smooth patch sewn over the mesh.
	vec3 meshed = NORMAL;
	vec2 real = cover(meshed, VERTEX, vec3(side, height, depth));
	NORMAL = normalize(mix(meshed, NORMAL, 0.75 * ink.x));

	ALBEDO = color * mix(1.0, real.y, 0.7 * (1.0 - ink.x)) * occlusion(COLOR.r) * mix(0.96, 1.03, crease) * (FRONT_FACING || crumpled ? 1.0 : 0.25);
	ROUGHNESS = mix(0.82, 0.55, ink.x);
	SPECULAR = 0.35;
	RIM = 0.3;
	RIM_TINT = 0.7;
}
