shader_type spatial;
// Leg pads, blocker and catching glove: stitched leather panels in the goalie's colours, with the marks of use.
// UV is the place on the piece of gear, (across, height) in metres, and UV2 is (panel / 10, depth). The panels and seams
// come from tools/players/goalie_gear.py.

#include "surface.gdshaderinc"
#include "material.gdshaderinc"

uniform vec3 color : source_color = vec3(0.8);
uniform vec3 stripe_color : source_color = vec3(0.1, 0.2, 0.6);
uniform vec3 edge_color : source_color = vec3(1.0);
// The same for the glove and blocker.
uniform vec3 glove_color : source_color = vec3(0.8);
uniform vec3 glove_stripe : source_color = vec3(0.1, 0.2, 0.6);
// 0 = slashes, 1 = blocks, 2 = bands, 3 = plain, 4 = chevrons, 5 = split.
uniform int design = 0;
// Whether the outer roll has the stripe colour.
uniform bool dark_roll = false;
// How worn it is, from 0 to 1, and a number that puts the marks in other places for every goalie.
uniform float wear : hint_range(0.0, 1.0) = 0.5;
uniform float luck = 0.0;

const int FACE = 0;
const int ROLL = 1;
const int BACK = 2;
const int INSIDE = 3;
const int BOARD = 4;
const int BOARD_SIDE = 5;
const int CUFF = 6;
const int POCKET = 7;
const int GLOVE_BACK = 8;
const float BOOT = 0.215;
const float KNEE = 0.665;

float above(float value, float limit) {
	float w = fwidth(value) + 0.0001;
	return smoothstep(limit - w, limit + w, value);
}

float between(float value, float low, float high) {
	return above(value, low) * (1.0 - above(value, high));
}

vec2 hash(vec2 p) {
	return fract(sin(vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3))) + luck * 17.0) * 43758.5453);
}

// The artwork: how much of the stripe colour, how much of the edge colour, and how far the nearest cut between two pieces
// of leather is, in metres. p.x runs from the inner edge at -0.14 to the outer one at 0.14 and p.y is the height.
vec3 artwork(vec2 p) {
	float stripe = 0.0;
	float edge = 0.0;
	float cut_line = 1.0;
	if (design == 0) {
		// One sweep up from the boot, and its answer at the thigh.
		float low = p.y - 0.55 * p.x;
		float high = p.y + 0.75 * p.x;
		stripe = max(between(low, 0.255, 0.360), above(high, 0.665));
		edge = max(between(low, 0.372, 0.392), between(high, 0.632, 0.652));
		cut_line = min(min(abs(low - 0.255), abs(low - 0.392)), abs(high - 0.632));
	} else if (design == 1) {
		stripe = max(1.0 - above(p.y, BOOT), above(p.y, KNEE));
		edge = between(p.y, 0.400, 0.425) * above(-p.x, -0.02);
		cut_line = min(abs(p.y - 0.400), abs(p.y - 0.425)) + 10.0 * step(0.02, p.x);
	} else if (design == 2) {
		stripe = max(between(p.y, 0.285, 0.335), between(p.y, 0.700, 0.765));
		edge = max(between(p.y, 0.350, 0.368), between(p.y, 0.675, 0.690));
		cut_line = min(min(abs(p.y - 0.285), abs(p.y - 0.368)), abs(p.y - 0.765));
	} else if (design == 4) {
		float peak = p.y + 0.8 * abs(p.x + 0.03);
		stripe = max(between(peak, 0.330, 0.415), between(peak, 0.560, 0.610)) + above(peak, 0.810);
		edge = between(peak, 0.430, 0.448);
		cut_line = min(min(abs(peak - 0.330), abs(peak - 0.448)), abs(peak - 0.560));
	} else if (design == 5) {
		float line = p.x - 0.35 * (p.y - 0.44);
		stripe = above(line, 0.012);
		edge = between(line, -0.012, 0.004);
		cut_line = min(abs(line - 0.012), abs(line + 0.012));
	}
	return vec3(clamp(stripe, 0.0, 1.0), edge, cut_line);
}

// Black streaks where pucks hit, in cells of 13 cm. Returns how dark they are.
float puck_marks(vec2 p) {
	float dark = 0.0;
	for (int layer = 0; layer < 2; layer++) {
		vec2 q = p / 0.13 + float(layer) * 7.31;
		vec2 cell = floor(q);
		vec2 dice = hash(cell);
		vec2 more = hash(cell + 31.0);
		vec2 from = q - cell - 0.3 - 0.4 * more;
		float angle = dice.x * PI;
		from = mat2(vec2(cos(angle), -sin(angle)), vec2(sin(angle), cos(angle))) * from;
		float smear = 1.0 - smoothstep(0.40, 1.0, length(from * vec2(2.6, 9.0 + 14.0 * more.x)));
		dark = max(dark, smear * step(1.0 - 0.55 * wear, dice.y) * (0.35 + 0.65 * more.y));
	}
	return dark;
}

void fragment() {
	vec2 p = vec2(UV.x, 1.0 - UV.y);
	float depth = 1.0 - UV2.y;
	int panel = int(UV2.x * 10.0 + 0.5);
	bool on_glove = panel >= BOARD;
	vec3 base = on_glove ? glove_color : color;
	vec3 stripe = on_glove ? glove_stripe : stripe_color;
	vec3 result = base;
	float thread = 0.0;
	float groove = 0.0;
	float front = 1.0;

	// The glove and blocker carry the same artwork as the pads.
	vec2 spot = p;
	if (panel == BOARD) {
		spot = vec2(p.x * 1.4, 0.44 + p.y * 2.0);
	} else if (panel == CUFF) {
		spot = vec2((p.y + 0.04) * 1.2, 0.36 + p.x * 1.7);
	}
	if (panel == FACE || panel == ROLL || panel == BOARD || panel == CUFF) {
		vec3 art = artwork(spot);
		result = mix(mix(result, stripe, art.x), edge_color, art.y);
		if (panel == ROLL && dark_roll) {
			result = stripe;
		}
		if (panel != ROLL) {
			thread = stitch(art.z - 0.005, p.x + p.y);
			groove = 1.0 - smoothstep(0.0006, 0.0014 + fwidth(art.z), art.z);
		}
	}
	if (panel == FACE) {
		thread = max(thread, max(stitch(abs(p.y - BOOT) - 0.008, p.x), stitch(abs(p.y - KNEE) - 0.008, p.x)));
		thread = max(thread, max(stitch(p.x + 0.127, p.y), stitch(p.x - 0.069, p.y)));
	} else if (panel == ROLL) {
		thread = max(thread, stitch(abs(p.x) - 0.128, p.y));
	} else if (panel == BOARD) {
		// A bound edge.
		float from_edge = min(0.100 - abs(p.x), 0.188 - abs(p.y));
		thread *= above(from_edge, 0.022);
		groove *= above(from_edge, 0.019);
		result = mix(stripe, result, above(from_edge, 0.007));
		thread = max(thread, stitch(from_edge - 0.0125, p.x + p.y));
	} else if (panel == BACK) {
		result = vec3(0.035);
		front = 0.0;
	} else if (panel == INSIDE || panel == BOARD_SIDE) {
		result = mix(vec3(0.035), base, panel == BOARD_SIDE ? 1.0 : 0.0);
	}

	// Dirt gathers in the leather and at the toe, and pucks leave black rubber on whatever faces them.
	float grime = texture(grain, p * 1.3 + luck).r;
	float patches = texture(grain, p * 0.31 + luck * 1.7).r;
	float low = on_glove ? 0.0 : 1.0 - smoothstep(0.07, 0.19, p.y);
	float marks = puck_marks(p + luck) * front * (panel == GLOVE_BACK ? 0.3 : 1.0) * smoothstep(0.35, 0.6, grime + 0.25);
	float dirt = wear * (0.16 * smoothstep(0.45, 0.75, patches) + 0.35 * low * smoothstep(0.3, 0.6, grime));
	result = mix(result, vec3(0.16, 0.155, 0.15), dirt);
	result = mix(result, vec3(0.03), 0.7 * marks);
	vec3 thread_color = mix(vec3(0.28), vec3(0.72), step(dot(result, vec3(0.333)), 0.35));
	result = mix(result * (1.0 - 0.45 * groove), thread_color, thread * 0.85);

	NORMAL = raise(NORMAL, VERTEX, thread * 0.0005 - groove * 0.0012);
	vec2 real = cover(NORMAL, VERTEX, vec3(p, depth));
	ALBEDO = result * occlusion(COLOR.r) * mix(0.93, 1.03, grime) * mix(1.0, real.y, 0.8);
	ROUGHNESS = clamp(0.44 + real.x + 0.25 * dirt + 0.15 * marks, 0.05, 1.0);
	SPECULAR = 0.45;
}
