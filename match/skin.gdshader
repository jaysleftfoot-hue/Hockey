shader_type spatial;
// Faces: a picture of real skin toned to the player's own, with wrinkles and pores, the shadow of beard and hair, and a
// little light passing through. What the model stores is described in tools/players/build_heads.py.
render_mode cull_disabled;

#include "hairline.gdshaderinc"

uniform sampler2D picture : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D detail : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap_anisotropic, hint_default_white;
// Turns the picture's skin into the player's, whose cheek has the color `tone`.
uniform vec3 tint = vec3(1.0);
uniform vec3 tone : source_color = vec3(0.8, 0.6, 0.5);
uniform vec3 hair_color : source_color = vec3(0.1, 0.07, 0.05);
uniform vec3 beard_color : source_color = vec3(0.1, 0.07, 0.05);
// How dark the beard and the scalp under the hair are.
uniform float beard_depth : hint_range(0.0, 1.0) = 0.0;
uniform float scalp : hint_range(0.0, 1.0) = 0.8;
// How deep the wrinkles are.
uniform float age : hint_range(0.0, 1.0) = 0.5;
// How red the cheeks, nose and ears are, and how many freckles there are.
uniform float flush : hint_range(0.0, 1.0) = 0.4;
uniform float freckles : hint_range(0.0, 1.0) = 0.0;
// Both ends of a scar. None when they are the same.
uniform vec4 scar = vec4(0.0);
// Makes the unevenness of the skin the player's own.
uniform vec2 luck = vec2(0.0);

varying float behind;
varying vec2 chart;

void vertex() {
	chart = CUSTOM0.xy;
	behind = smoothstep(-0.015, -0.035, VERTEX.z);
}

float blot(vec2 spot, vec2 middle, vec2 size) {
	vec2 away = (vec2(abs(spot.x), spot.y) - middle) / size;
	return exp(-dot(away, away));
}

vec3 cell_luck(vec2 cell) {
	vec3 p = fract(vec3(cell.xyx) * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yzx + 33.33);
	return fract((p.xxy + p.yzz) * p.zyx);
}

// Short hairs lying on the skin, at most one in every square: how much of them shows (x), and a tilt that rounds them (yz).
// len and size are in metres, dot_size is how much of the skin a pixel covers, and way is where they point.
vec3 short_hairs(vec2 at, float dot_size, float size, float len, vec2 way, float chance, float seed) {
	// Every layer of hairs has its squares at another angle, or they would show as a grid.
	mat2 tilted = mat2(vec2(cos(seed * 0.7), sin(seed * 0.7)), vec2(-sin(seed * 0.7), cos(seed * 0.7)));
	vec2 square = tilted * at / size + seed * vec2(0.37, 0.61);
	way = tilted * way;
	vec3 own = cell_luck(floor(square) + seed * 19.0);
	float turn = (own.z - 0.5) * 1.5;
	way = vec2(way.x * cos(turn) - way.y * sin(turn), way.x * sin(turn) + way.y * cos(turn));
	vec2 away = fract(square) - 0.25 - 0.50 * own.xy;
	float more = fract(own.x * 13.7 + own.y * 7.1);
	float half_length = 0.5 * len / size * mix(0.4, 1.2, more);
	float along = dot(away, way);
	float across = dot(away, vec2(-way.y, way.x));
	vec2 off = vec2(max(abs(along) - half_length, 0.0), across);
	// A hair is thinner than a pixel, mostly. Then it is wider and fainter instead.
	float thick = 0.000085 * mix(0.8, 1.4, own.y) / size;
	float pixel = dot_size / size * 0.90;
	float wide = max(thick, pixel);
	float cover = smoothstep(wide * 1.25, wide * 0.45, length(off)) * min(thick * 1.5 / wide, 1.0) * step(fract(own.z * 9.3 + own.x * 5.1), chance);
	return vec3(cover, vec2(-way.y, way.x) * across / wide * cover);
}

void fragment() {
	vec2 spot = vec2(UV2.x, 1.0 - UV2.y);
	// Has to be out here: how much changes from pixel to pixel is not known inside an if, and single pixels would turn black.
	float pixel = max(length(dFdx(chart)), length(dFdy(chart)));
	float hairs = smoothstep(0.35, 0.65, texture(grain, UV * vec2(23.0, 41.0)).r);
	float patches = texture(grain, UV * vec2(1.7, 3.1) + luck).r;
	float mottle = texture(grain, UV * vec2(7.3, 13.1) + luck.yx).r;
	float height = above_hairline(COLOR.b, spot);
	float is_front = FRONT_FACING ? 1.0 : 0.6;

	vec3 skin = texture(picture, UV).rgb * tint;
	// The pictures come with hair on the scalp, in the wrong place for most.
	skin = mix(skin, tone * mix(0.9, 1.04, patches), smoothstep(-0.006, 0.020, COLOR.b * 0.08 - 0.04));
	skin *= mix(vec3(0.90, 0.85, 0.83), vec3(1.06, 1.07, 1.08), patches) * mix(vec3(0.97, 0.94, 0.93), vec3(1.03, 1.05, 1.05), mottle);

	// Blood shows where the skin is thin: cheeks, nose, ears and chin. A rink is cold and the work is hard.
	float red = 0.85 * blot(spot, vec2(0.043, 1.728), vec2(0.018, 0.017)) + 0.75 * blot(spot, vec2(0.0, 1.724), vec2(0.013, 0.012))
			+ smoothstep(0.074, 0.080, abs(spot.x)) * step(1.70, spot.y) * step(spot.y, 1.800) + 0.25 * blot(spot, vec2(0.0, 1.660), vec2(0.018, 0.010));
	red *= flush * mix(0.55, 1.25, patches);
	skin *= mix(vec3(1.0), vec3(1.02, 0.70, 0.66), clamp(red, 0.0, 1.0));
	// Tired skin under the eyes and in their corners.
	float tired = blot(spot, vec2(0.029, 1.7535), vec2(0.014, 0.0055)) * mix(0.35, 0.75, age);
	skin *= mix(vec3(1.0), vec3(0.80, 0.72, 0.76), tired);
	// Lips in the pictures are close to painted.
	float lips = on_lips(spot);
	skin = mix(skin, mix(vec3(dot(skin, vec3(0.35, 0.5, 0.15))) * vec3(1.18, 0.74, 0.68), skin, 0.45) * vec3(0.98, 0.86, 0.84), lips);

	// Freckles over the nose and cheeks, and a mole or two anywhere.
	if (freckles > 0.0) {
		vec2 at = spot / 0.0028 + luck * 50.0;
		vec3 own = cell_luck(floor(at));
		float dot_size = mix(0.10, 0.34, own.z);
		float freckle = smoothstep(dot_size, dot_size * 0.35, distance(fract(at), 0.3 + 0.4 * own.xy));
		float where = clamp(1.3 * blot(spot, vec2(0.022, 1.738), vec2(0.036, 0.022)) + 0.35 * blot(spot, vec2(0.0, 1.800), vec2(0.05, 0.022)), 0.0, 1.0);
		skin *= mix(vec3(1.0), vec3(0.74, 0.56, 0.44), freckle * step(1.0 - freckles * where, own.x));
	}
	vec2 field = spot / 0.026 + luck * 17.0;
	vec3 mole = cell_luck(floor(field));
	float spot_size = mix(0.022, 0.050, mole.z);
	skin *= mix(vec3(1.0), vec3(0.42, 0.30, 0.26), step(0.94, mole.x) * (1.0 - lips) * smoothstep(spot_size, spot_size * 0.45, distance(fract(field), 0.25 + 0.5 * mole.yz)));

	// Up close a beard is hairs with skin between them. From further away, where a hair is much smaller than a pixel, it is their
	// colour evened out. Longer beards have cards of hair on top, which run together at the same distance.
	vec3 hair_tilt = vec3(0.0);
	float shape = shaped(spot);
	float growth = grown(COLOR.g) * (1.0 - lips);
	bool is_long = beard_kind >= 3 && beard_kind != 8;
	// Next to a shaped beard there are a few hairs since this morning.
	float stubble = growth * (beard_kind == 9 ? max(shape, 0.45) : max(shape, 0.07));
	stubble *= beard_depth * mix(1.0, smoothstep(0.25, 0.62, mix(patches, mottle, 0.35)), 0.45 * smoothstep(0.018, 0.048, abs(spot.x)));
	float beard = 0.0;
	if (stubble > 0.01) {
		float far = smoothstep(0.00025, 0.0012, pixel);
		float hidden = 0.0;
		if (far < 1.0) {
			// Down on the cheeks and forward under the chin, and out from under the nose.
			float outward = smoothstep(0.034, 0.024, abs(spot.x)) * smoothstep(1.695, 1.699, spot.y) * smoothstep(0.0, 0.007, abs(spot.x));
			vec2 way = normalize(vec2(sign(spot.x) * mix(-0.30, 1.1, outward), -1.0));
			float len = beard_kind == 1 || beard_kind == 0 ? 0.00055 : (beard_kind == 2 ? 0.00100 : (beard_kind == 8 ? 0.00125 : mix(0.00055, 0.00125, shape)));
			for (int i = 0; i < 4; i++) {
				vec3 one = short_hairs(chart, pixel, 0.00150 + 0.00013 * float(i), len, way, stubble, float(i) + 1.0);
				one *= is_long ? mix(0.60, 1.0, shape) : 1.0;
				hidden = max(hidden, one.x);
				hair_tilt += one;
			}
		}
		// The shadow of the hairs and of their roots inside the skin: soft, and never dark enough to look like paint.
		float shade = stubble * mix(beard_kind == 8 ? 0.42 : 0.28, 0.86, is_long ? shape : 0.0);
		// Short grey hairs on dark skin show one by one, but as a whole they never make it paler.
		vec3 whole = is_long ? beard_color : min(beard_color, skin * 0.95);
		vec3 root_tone = mix(whole, skin * vec3(0.62, 0.58, 0.60), 0.30);
		vec3 near_skin = mix(mix(skin, root_tone, shade), beard_color * mix(0.65, 0.9, hairs), hidden * 0.92);
		float even = clamp(stubble * (is_long ? mix(0.55, 1.10, shape) : 0.72), 0.0, 0.92) * mix(0.90, 1.0, hairs);
		skin = mix(near_skin, mix(skin, whole * 0.85, even), far);
		beard = mix(max(shade, hidden), even, far);
		hair_tilt *= 1.0 - far;
	}
	// Hair starts more suddenly on the neck, where it is cut, than at the front.
	float cap = smoothstep(mix(0.004, 0.000, behind), mix(0.018, 0.010, behind), height + 0.006 * (mottle - 0.5));
	if (height > -0.008 && cap < 1.0) {
		// Single hairs come first.
		float chance = smoothstep(-0.008, 0.008, height + 0.004 * (mottle - 0.5));
		for (int i = 0; i < 3; i++) {
			cap = max(cap, 0.85 * short_hairs(chart, pixel, 0.00140 + 0.00015 * float(i), 0.0013, vec2(0.0, -1.0), chance, float(i) + 7.0).x);
		}
	}
	cap *= scalp;
	skin = mix(skin, hair_color * 0.50 + skin * mix(0.14, 0.02, smoothstep(0.8, 1.0, scalp)), cap * mix(0.74 + 0.24 * smoothstep(0.8, 1.0, scalp), 0.98, hairs));

	// An old cut: a thin pale line that sits a little deeper.
	vec2 along = scar.zw - scar.xy;
	float reach = clamp(dot(spot - scar.xy, along) / max(dot(along, along), 1e-9), 0.0, 1.0);
	float cut = dot(along, along) > 0.0 ? 1.0 - smoothstep(0.0006, 0.0015, distance(spot, scar.xy + along * reach)) : 0.0;
	skin = mix(skin, mix(skin, vec3(0.86, 0.62, 0.56), 0.30) * 1.12, cut);

	// Smoothed edges can read values just outside 0 to 1, and the root of a negative number glows white. Shadows on skin are warm.
	float open = sqrt(clamp(COLOR.r, 0.0, 1.0));
	ALBEDO = skin * mix(vec3(0.42, 0.33, 0.31), vec3(1.0), open) * is_front;
	vec2 tilt = (texture(detail, UV).rg * 2.0 - 1.0) * mix(0.10, 0.85, age * age);
	// Pores.
	tilt += (vec2(hairs, texture(grain, UV * vec2(41.0, 23.0)).r) - 0.5) * 0.09;
	tilt += hair_tilt.yz * 0.35;
	vec3 bent = NORMAL + TANGENT * tilt.x + BINORMAL * tilt.y;
	// In tight creases such as the lips the directions can cancel out, which would glow white.
	float size = dot(bent, bent);
	NORMAL = size > 0.01 && size < 100.0 ? bent / sqrt(size) : VIEW;
	// Skin shines a little more where it's oily and less through a beard. Lips are moist.
	float oil = texture(grain, UV * vec2(5.0, 9.0)).r;
	float shine = blot(spot, vec2(0.0, 1.745), vec2(0.012, 0.030)) + 0.6 * blot(spot, vec2(0.0, 1.805), vec2(0.040, 0.016));
	ROUGHNESS = mix(mix(mix(0.62, 0.50, shine), 0.70, oil), 0.85, max(beard, cap));
	ROUGHNESS = mix(ROUGHNESS, 0.50, lips);
	SPECULAR = 0.34 * open * is_front * (1.0 - 0.7 * max(cap, beard));
	SSS_STRENGTH = 0.22 * (1.0 - clamp(max(beard, cap), 0.0, 1.0));
}