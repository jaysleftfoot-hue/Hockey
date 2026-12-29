shader_type spatial;
// Beards: small cards with a few coarse hairs on each, rooted on the skin and cut to the kind of beard. Everyone shares the
// cards. held_points says how far each point of this player's face is from the middle face, and every card moves along.
// What the cards store is described in tools/players/build_heads.py. Blended, because a hair is thinner than a
// pixel: cut out, it would be a row of specks. All hairs are nearly the same colour, so their order hardly shows. The solid
// parts keep their distance, or the rink's glass behind the player would be painted over them.
render_mode cull_disabled, depth_prepass_alpha;

#include "hairline.gdshaderinc"

// Hairs: tone in red, luck in green, round shape in blue.
uniform sampler2D picture : filter_linear_mipmap_anisotropic;
// Top half: how far the skin point moved. Bottom half: the way it faces.
uniform sampler2D held_points : filter_nearest, repeat_disable;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap, hint_default_white;
uniform vec3 color : source_color = vec3(0.1, 0.07, 0.05);
// The share of hairs that are grey.
uniform float grey = 0.0;
// How thickly it grows, how much of a hair's full length is left, and how far it stands off the skin.
uniform float density = 0.8;
uniform float cut = 1.0;
uniform float loft = 1.0;
// The share of cards that have only a few loose hairs instead of a lock.
uniform float loose = 0.0;
// The player's head size, see PlayerLooks.size_of.
uniform vec3 size = vec3(1.0);
// With a helmet on, the chin strap presses the beard flat.
uniform bool strapped = false;

// What hair turns to with age.
const vec3 GREY = vec3(0.27, 0.25, 0.225);

varying flat vec2 own;
varying float far;
varying float edge;
varying float hidden;
varying float deep;


vec3 held(ivec3 number, vec3 share, int down) {
	ivec3 row = number / 128;
	return texelFetch(held_points, ivec2(number.x % 128, row.x + down), 0).xyz * share.x
			+ texelFetch(held_points, ivec2(number.y % 128, row.y + down), 0).xyz * share.y
			+ texelFetch(held_points, ivec2(number.z % 128, row.z + down), 0).xyz * share.z;
}

void vertex() {
	vec2 root = vec2(UV2.x, 1.0 - UV2.y);
	hidden = 0.0;
	deep = COLOR.r;
	own = vec2(COLOR.g, fract(COLOR.g * 57.31));
	// Thinner towards the edges, on the cheeks more than on the chin, and never quite even. A card grows if its luck says so.
	float patchy = texture(grain, root * vec2(19.0, 15.0)).r;
	float cheek = smoothstep(0.028, 0.050, abs(root.x));
	float grows = grown(COLOR.b);
	edge = grows;
	float chance = 1.35 * shaped(root) * grows * mix(1.0, smoothstep(0.65 - density, 1.25 - density, patchy), 0.15 + 0.50 * cheek) * mix(0.55, 1.0, density);
	if (own.x >= chance) {
		VERTEX = vec3(0.0);
	} else {
		vec3 number = floor(CUSTOM0.xyz);
		vec3 share = (CUSTOM0.xyz - number) / 0.98;
		share /= share.x + share.y + share.z;
		ivec3 numbers = ivec3(number);
		int down = textureSize(held_points, 0).y / 2;
		vec3 moved = held(numbers, share, 0);
		vec3 facing = normalize(held(numbers, share, down));
		float high = CUSTOM0.w * 0.001 * loft;
		if (strapped) {
			float press = min(COLOR.a / 0.6, 1.0);
			high = mix(high, min(high, 0.0006), press);
			deep *= mix(1.0, 0.72, press);
			hidden = COLOR.a;
		}
		// The cards come with straight directions, which the neck has turned by now: that tells how he holds his head.
		mat3 turned = mat3(cross(NORMAL, TANGENT), NORMAL, TANGENT);
		VERTEX += turned * (size * (moved + facing * high));
		NORMAL = normalize(turned * (facing / size));
	}
	float distance = length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
	// Metres in a pixel. From further away the skin shows the beard's colour instead.
	far = smoothstep(0.00025, 0.0012, 2.0 * distance / (PROJECTION_MATRIX[1][1] * VIEWPORT_SIZE.y));
}

varying vec3 strand;

void fragment() {
	// Values run past their ends at the rim of very thin cards.
	float depth = clamp(deep, 0.0, 1.0);
	// Trimmed hair ends early: the picture runs faster along it, so it still ends in points.
	float along = (1.0 - UV.y) / (cut * mix(0.70, 1.10, own.y));
	// The last quarter of the picture has the loose hairs.
	vec2 at = vec2(fract(own.y * 11.3) < loose ? 0.75 + fract(UV.x * 4.0 - 0.0001) * 0.25 : UV.x, 1.0 - clamp(along, 0.0, 1.0));
	vec4 hair = textureGrad(picture, at, dFdx(UV), dFdy(UV));
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
	vec3 across = normalize(dFdx(VERTEX) * dFdy(UV.y) - dFdy(VERTEX) * dFdx(UV.y) + vec3(1e-9, 0.0, 0.0));
	strand = normalize(dFdx(VERTEX) * dFdy(UV.x) - dFdy(VERTEX) * dFdx(UV.x) + vec3(0.0, 1e-9, 0.0));
	// A card seen exactly from its edge has no direction to go by.
	if (!(dot(across, across) < 2.0) || !(dot(strand, strand) < 2.0)) {
		across = vec3(0.0);
		strand = vec3(0.0, 1.0, 0.0);
	}
	// Every hair its own tone: darker and warmer at the root, lighter towards the tip and on the thin edges.
	float luck = hair.g;
	// Where hairs are thinner than a pixel their numbers mix, and choosing by them would flicker: there a card has one tone.
	float apart = smoothstep(4.0, 1.5, length(vec2(dFdx(UV.x), dFdy(UV.x))) * 1024.0);
	vec3 dye = color * mix(1.0, mix(0.76, 1.26, fract(luck * 7.7 + own.y * 3.0)), apart) * mix(vec3(0.70, 0.66, 0.64), vec3(1.30, 1.24, 1.16), clamp(along * 0.8 + 0.35 * (1.0 - edge), 0.0, 1.0));
	// One in ten is redder, and some have gone grey.
	dye *= mix(vec3(1.0), vec3(1.55, 1.05, 0.80), step(0.90, fract(luck * 3.1 + own.x * 13.0)) * apart);
	vec3 mixed = mix(color, GREY, grey);
	vec3 single = mix(dye, GREY * mix(0.75, 1.05, luck), step(fract(luck * 5.3 + own.x * 29.0), grey));
	// Neighbours never differ as much as a grey and a dark hair side by side would.
	dye = mix(mix(dye, GREY, grey), single, 0.55 * apart);
	dye = mix(dye, mixed, far * 0.8);
	ALBEDO = dye * mix(hair.r / 0.55, 1.0, far * 0.7) * mix(mix(0.30, 1.0, depth), 0.85, far * 0.7);
	ALBEDO = clamp(ALBEDO, color * 0.12, vec3(1.0));
	NORMAL = normalize(NORMAL + across * (hair.b - 0.5) * 0.7 * (1.0 - far));
	ALPHA = clamp(hair.a * 1.25, 0.0, 1.0) * step(along, 1.0) * smoothstep(0.80, 0.60, hidden);
	ROUGHNESS = 0.70;
	SPECULAR = 0.10;
	AO = mix(0.35, 1.0, depth);
	AO_LIGHT_AFFECT = 0.4;
}

// The same bands of light as on the hair of the head, but duller and more broken up.
void light() {
	float facing = dot(NORMAL, LIGHT);
	DIFFUSE_LIGHT += clamp((facing + 0.30) / 1.30, 0.0, 1.0) * ATTENUATION * LIGHT_COLOR / PI;
	vec3 middle = normalize(LIGHT + VIEW);
	float shine = dot(normalize(strand + NORMAL * (own.y - 0.5) * 0.5), middle);
	float band = pow(max(1.0 - shine * shine, 0.0), 18.0) * smoothstep(-0.1, 0.5, facing);
	SPECULAR_LIGHT += band * 0.07 * (0.04 + sqrt(ALBEDO) * 0.55) * ATTENUATION * LIGHT_COLOR;
}