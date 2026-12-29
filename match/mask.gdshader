shader_type spatial;
// Painted goalie mask under a glossy clear coat. The artwork is original and drawn here from the
// team's colours, so every league pack gets custom masks. Positions are metres on the head.

#include "surface.gdshaderinc"

uniform vec3 base_color : source_color = vec3(0.05, 0.15, 0.45);
uniform vec3 accent_color : source_color = vec3(0.4, 0.7, 1.0);
// 0 = lightning, 1 = beast, 2 = flames, 3 = scales, 4 = stripes, 5 = wings, 6 = claws, 7 = crown
uniform int art = 0;
uniform vec2 seed = vec2(0.0);
uniform sampler2D crest : filter_linear_mipmap_anisotropic, repeat_disable, hint_default_transparent;

// The team's own pictures, if it has any. The paint is wrapped round the head with the front in the middle.
uniform sampler2D logo : source_color, filter_linear_mipmap_anisotropic, repeat_disable, hint_default_transparent;
uniform sampler2D paint : source_color, filter_linear_mipmap_anisotropic, repeat_disable, hint_default_transparent;
uniform bool has_logo = false;
uniform bool has_paint = false;

const float EYE_LINE = 1.874;

float noise(vec2 p) {
	return texture(grain, p + seed).r;
}

float inside(float d) {
	float w = fwidth(d) + 0.0002;
	return 1.0 - smoothstep(-w, w, d);
}

vec4 print_at(sampler2D image, vec2 uv) {
	bool within = all(greaterThan(uv, vec2(0.0))) && all(lessThan(uv, vec2(1.0)));
	return texture(image, clamp(uv, 0.0, 1.0)) * (within ? 1.0 : 0.0);
}

vec3 lightning(vec2 p, vec3 dark, vec3 bright) {
	// Three jagged bolts on each side strike back from the brow, over storm clouds.
	vec3 color = mix(dark, base_color, smoothstep(0.30, 0.75, noise(p * 1.1)));
	float along = abs(p.x);
	float glow = 1.0;
	float bolt = 1.0;
	for (int i = 0; i < 3; i++) {
		float start = 1.700 + 0.075 * float(i) + 0.02 * seed.x;
		float slope = 0.10 + 0.22 * float(i);
		float zig = abs(fract(along * 19.0 + seed.y + 0.37 * float(i)) - 0.5) * 0.050;
		float off = abs(p.y - start - slope * along - zig) - 0.0075 * (1.0 - along / 0.24);
		bolt = min(bolt, off);
	}
	glow = exp(-max(bolt, 0.0) * 110.0);
	color = mix(color, bright, 0.75 * glow);
	return mix(color, vec3(0.95), inside(bolt));
}

// Two bold sweeps from the chin over the ear, on a white mask.
vec3 stripes(vec2 p, vec3 bright) {
	float along = abs(p.x);
	float sweep = p.y - 1.655 - 0.9 * along + 1.1 * along * along;
	vec3 color = mix(vec3(0.86), base_color, inside(abs(sweep - 0.060) - 0.026));
	color = mix(color, bright, inside(abs(sweep - 0.101) - 0.007));
	// The crown has the team's colour too, with a band down the middle.
	color = mix(color, base_color, inside(1.888 - p.y));
	color = mix(color, bright, inside(abs(p.y - 1.884) - 0.004));
	return mix(color, vec3(0.86), inside(max(along - 0.012, 1.888 - p.y)));
}

// Rows of long feathers swept back along the sides.
vec3 wings(vec2 p, vec3 dark, vec3 bright) {
	float along = abs(p.x);
	float up = p.y - 1.68;
	vec3 color = mix(dark, base_color, 0.35);
	// From the outer row in, each lying over the one before.
	for (int i = 4; i >= 0; i--) {
		float r = length(vec2(along - 0.015, up * 0.9));
		float turn = atan(up * 0.9, along - 0.015);
		float reach = 0.060 + 0.042 * float(i);
		float feather = fract(turn * (3.2 + 1.1 * float(i)) + 0.5 * float(i % 2));
		float tip = reach + 0.022 * sqrt(max(1.0 - pow(abs(feather - 0.5) * 2.0, 2.0), 0.0));
		float cover_here = inside(r - tip);
		vec3 tone = mix(i % 2 == 0 ? base_color : bright, vec3(0.88), 0.5 * smoothstep(reach - 0.02, tip, r));
		tone *= 0.55 + 0.45 * smoothstep(0.0, 0.10, min(feather, 1.0 - feather));
		tone = mix(tone, dark, inside(abs(feather - 0.5) * 0.05 - 0.0009) * 0.6);
		color = mix(color, tone, cover_here);
	}
	return color;
}

// Something tore four slashes through the paint.
vec3 claws(vec2 p, vec3 dark, vec3 bright) {
	vec3 color = mix(base_color, dark, 0.8 * smoothstep(1.72, 1.92, p.y));
	color = mix(color, color * 1.35, 0.5 * noise(p * vec2(1.2, 5.0)));
	float along = abs(p.x);
	float ragged = 0.004 * (noise(p * 9.0) - 0.5);
	for (int i = 0; i < 4; i++) {
		float line = p.y - 1.945 + 0.052 * float(i) + 0.62 * (along - 0.02) + 0.9 * pow(along - 0.09, 2.0);
		float width = 0.0105 * smoothstep(0.0, 0.05, along - 0.034) * smoothstep(0.215 - 0.012 * float(i), 0.12, along);
		float gap = abs(line + ragged) - width;
		color = mix(color, bright, inside(gap - 0.0028) * step(0.001, width));
		color = mix(color, vec3(0.008), inside(gap) * step(0.001, width));
	}
	return color;
}

// Points of a crown round the top, with a jewel under each, over a plain field.
vec3 crown(vec2 p, vec3 dark, vec3 bright) {
	vec3 color = mix(base_color, dark, 0.45 * smoothstep(1.80, 1.64, p.y));
	float at = p.x / 0.052;
	float tooth = abs(fract(at) - 0.5) * 2.0;
	float top = 1.862 + 0.046 * tooth * tooth;
	float band = max(p.y - top, 1.836 - p.y);
	vec3 gold = mix(bright, vec3(0.92), 0.55 * smoothstep(1.84, 1.90, p.y));
	color = mix(color, dark, inside(band - 0.0035));
	color = mix(color, gold, inside(band));
	vec2 jewel = vec2((fract(at + 0.5) - 0.5) * 0.052, p.y - 1.8535);
	color = mix(color, base_color * 0.7, inside(abs(jewel.x) + abs(jewel.y) - 0.0075));
	color = mix(color, dark, inside(abs(p.y - 1.8425) - 0.0011) * step(1.836, p.y));
	// The jaw answers in the same colour.
	return mix(color, gold, inside(abs(p.y - 1.668 - 0.35 * abs(p.x)) - 0.0055));
}

vec3 flames(vec2 p, vec3 dark, vec3 bright) {
	float lick = p.y + 0.17 * noise(vec2(p.x * 2.6, p.y * 0.7)) + 0.05 * noise(vec2(p.x * 8.0, p.y * 2.0));
	vec3 color = mix(base_color, dark, smoothstep(1.80, 1.92, p.y));
	color = mix(color, bright, inside(lick - 1.968));
	color = mix(color, mix(bright, vec3(0.95), 0.75), inside(lick - 1.922));
	return mix(color, dark, inside(abs(lick - 1.968) - 0.0022));
}

vec3 scales(vec2 p, vec3 dark, vec3 bright) {
	vec2 q = p / vec2(0.017, 0.0125);
	float row = floor(q.y);
	vec2 cell = vec2(fract(q.x + 0.5 * mod(row, 2.0)) - 0.5, fract(q.y));
	float edge = length(vec2(cell.x * 1.5, cell.y - 0.15));
	vec3 color = mix(base_color, dark, smoothstep(0.35, 0.65, noise(p * 1.6)));
	color = mix(mix(color, bright, 0.75 * (1.0 - smoothstep(0.0, 0.8, edge))), dark, 0.7 * smoothstep(0.62, 0.78, edge));
	return mix(color, bright, 0.7 * inside(abs(noise(p * 0.9) - 0.5) - 0.02));
}

// A snarling animal: the goalie looks out through its open mouth.
vec3 beast(vec3 p, vec3 dark, vec3 bright) {
	// Fur streams back from the nose.
	vec2 from_nose = vec2(p.x, p.z - 1.847);
	float angle = atan(from_nose.x, from_nose.y);
	float streak = noise(vec2(angle * 0.9, length(vec3(from_nose, p.y)) * 0.55));
	float tuft = noise(vec2(angle * 2.6, length(vec3(from_nose, p.y)) * 1.3));
	vec3 color = mix(dark, base_color, smoothstep(0.32, 0.55, streak));
	color = mix(color, bright, 0.8 * smoothstep(0.54, 0.72, tuft));
	if (p.y > 0.0) {
		return color;
	}
	// Muzzle and nose.
	float muzzle = length((vec2(p.x, p.z) - vec2(0.021, 1.8455)) / vec2(0.027, 0.0155));
	color = mix(color, mix(bright, vec3(0.92), 0.7), 0.9 * (1.0 - smoothstep(0.75, 1.1, muzzle)));
	float nose = length((vec2(p.x, p.z) - vec2(0.0, 1.8615)) / vec2(0.0175 - 0.5 * (1.8615 - p.z), 0.0085));
	color = mix(color, vec3(0.012), inside(nose - 1.0));
	// Angry slanted eyes.
	vec2 eye = vec2(p.x - 0.041, p.z - EYE_LINE - 0.004);
	eye = mat2(vec2(0.94, -0.34), vec2(0.34, 0.94)) * eye;
	float lid = abs(eye.y) - 0.0085 * (1.0 - pow(abs(eye.x) / 0.0205, 2.0));
	color = mix(color, vec3(0.012), inside(lid - 0.0035));
	vec3 glow = mix(vec3(1.0, 0.80, 0.05), vec3(1.0, 0.45, 0.02), smoothstep(0.004, 0.010, length(eye)));
	color = mix(color, glow, inside(lid));
	color = mix(color, vec3(0.01), inside(length(eye * vec2(1.6, 1.0)) - 0.0045));
	// Gums and teeth around the opening, longest at the fangs.
	float fang = exp(-pow((p.x - 0.040) / 0.007, 2.0));
	float tooth = abs(fract(p.x / 0.0125) - 0.5) * 2.0;
	float gum = max(abs(p.z - 1.8330) - 0.0075, p.x - 0.062);
	color = mix(color, vec3(0.30, 0.02, 0.025), inside(gum));
	float bite = p.z - (1.8260 + 0.0125 * tooth - 0.006 * fang);
	color = mix(color, vec3(0.90, 0.87, 0.76), inside(max(-bite, gum)));
	float jaw = max(abs(p.z - 1.6745) - 0.008, p.x - 0.040);
	color = mix(color, vec3(0.30, 0.02, 0.025), inside(jaw));
	float lower = p.z - (1.6825 - 0.013 * tooth);
	return mix(color, vec3(0.90, 0.87, 0.76), inside(max(lower, jaw)));
}

void fragment() {
	float side = UV.x;
	float height = 1.0 - UV.y;
	float depth = 1.0 - UV2.y;
	vec3 dark = base_color * 0.12 + 0.004;
	vec3 bright = mix(accent_color, vec3(0.9), 0.15);
	// Wrap the artwork around the sides so it doesn't smear there.
	vec2 wrapped = vec2(side + (depth + 0.05) * 0.9 * sign(side), height);

	vec3 color;
	if (art == 1) {
		color = beast(vec3(abs(side), depth, height), dark, bright);
	} else if (art == 2) {
		color = flames(wrapped, dark, bright);
	} else if (art == 3) {
		color = scales(wrapped, dark, bright);
	} else if (art == 4) {
		color = stripes(wrapped, bright);
	} else if (art == 5) {
		color = wings(wrapped, dark, bright);
	} else if (art == 6) {
		color = claws(wrapped, dark, bright);
	} else if (art == 7) {
		color = crown(wrapped, dark, bright);
	} else {
		color = lightning(wrapped, dark, bright);
	}

	// Team badge on both sides, above the straps.
	vec2 badge_uv = vec2(0.5 + sign(side) * (depth - 0.040) / 0.038, 0.5 + (1.869 - height) / 0.038);
	if (has_paint) {
		vec2 spot = vec2(0.5 + atan(side, 0.02 - depth) / TAU, (1.95 - height) / 0.38);
		// Sized by distance, so there is no line where the picture's ends meet behind the head.
		float blur = 1.3 * max(length(dFdx(vec3(side, depth, height))), length(dFdy(vec3(side, depth, height))));
		vec4 own = textureGrad(paint, spot, vec2(blur, 0.0), vec2(0.0, blur * 2.0));
		color = mix(color, own.rgb, own.a);
	} else if (abs(side) > 0.05) {
		float disc = inside(length(badge_uv - 0.5) - 0.5);
		color = mix(color, vec3(0.92), disc);
		vec4 own = print_at(logo, badge_uv);
		color = has_logo ? mix(color, own.rgb, own.a * disc) : mix(color, base_color * 0.8, print_at(crest, badge_uv).a);
	}
	// The inside is plain dark padding.
	float lining = step(0.5, UV2.x);
	color = mix(color, vec3(0.012), lining);

	ALBEDO = color * occlusion(COLOR.r);
	// A little metal flake in the paint.
	METALLIC = 0.25 * (1.0 - lining);
	ROUGHNESS = mix(0.32, 0.9, lining);
	CLEARCOAT = 1.0 - lining;
	CLEARCOAT_ROUGHNESS = 0.03;
}
