shader_type spatial;
render_mode unshaded, shadows_disabled, cull_disabled;
// Everything in the building that is not ice or people, drawn in one go. Like the crowd, it is lit by a simple
// formula, because the arena's real lights only cover the ice.

#include "res://rink/building.gdshaderinc"

// General light in the building, and the light that bounces up from the ice.
uniform float house_light = 0.3;
uniform float ice_light = 0.8;
uniform vec3 light_tint = vec3(1.0);
uniform sampler2D ribbon_text : repeat_enable, filter_linear_mipmap_anisotropic, hint_default_black;
uniform sampler2D crest : repeat_disable, filter_linear_mipmap_anisotropic, hint_default_transparent;
uniform vec3 ribbon_color = vec3(0.2, 0.4, 0.8);
// The painting on the end walls, the championship banners, and a team's own banner picture.
uniform sampler2D mural : source_color, repeat_disable, filter_linear_mipmap_anisotropic, hint_default_transparent;
uniform sampler2D titles : repeat_disable, filter_linear_mipmap_anisotropic, hint_default_transparent;
uniform sampler2D banner : source_color, repeat_disable, filter_linear_mipmap_anisotropic, hint_default_transparent;
uniform bool has_banner = false;
// What can be seen through big windows.
uniform vec3 sky_low = vec3(0.16, 0.11, 0.13);
uniform vec3 sky_high = vec3(0.015, 0.03, 0.08);
uniform float excitement = 0.0;

varying float shade;
varying flat int kind;

void vertex() {
	kind = int(UV2.x + 0.5);
	COLOR.rgb = pow(COLOR.rgb, vec3(2.2));
	vec3 p = VERTEX;
	vec3 n = NORMAL;
	vec3 to_ice = vec3(clamp(p.x, -20.0, 20.0), 1.0, clamp(p.z, -7.0, 7.0)) - p;
	float away = length(to_ice);
	to_ice /= max(away, 0.01);
	// Every surface is seen from inside, so point it that way.
	n = dot(n, vec3(0.0, 8.0, 0.0) - p) < 0.0 ? -n : n;
	float bounce = (0.3 + 0.7 * max(dot(n, to_ice), 0.0)) / (1.0 + away * away * 0.0022);
	float above = 0.62 + 0.38 * n.y;
	shade = house_light * above + ice_light * bounce;
	if (kind == FABRIC) {
		// Steep cloth is darker, which shows the folds.
		shade *= mix(0.35, 1.1, smoothstep(0.55, 1.0, abs(n.y)));
	}
}

void fragment() {
	vec3 color = COLOR.rgb;
	vec3 lit = light_tint * shade;
	vec3 result;
	if (kind == SEATS) {
		// One seat every 0.56 m: UV.y is 0 at the bottom of the seat and 1 at the top.
		float x = abs(fract(UV.x / 0.56) - 0.5) * 2.0;
		float gap = smoothstep(0.80, 0.92, x + 0.10 * smoothstep(0.7, 1.0, UV.y));
		gap = mix(0.16, gap, detail(UV, 0.5));
		result = color * lit * mix(0.75, 1.15, UV.y) * (1.0 - 0.85 * gap);
	} else if (kind == BENCH) {
		result = surface_color(WOOD, UV * vec2(1.0, 0.4), color) * lit;
	} else if (kind == SUITE) {
		result = room(UV, color, UV2.y);
	} else if (kind == RIBBON) {
		float scroll = UV.x / 19.0 - TIME * 0.045;
		float ink = texture(ribbon_text, vec2(scroll, 1.0 - UV.y)).r;
		vec3 back = ribbon_color * (0.55 + 0.45 * sin(UV.x * 0.35 + TIME * 0.8));
		result = mix(back, vec3(1.0), ink) * (0.95 + 1.6 * excitement * step(0.5, fract(TIME * 3.0)));
		result *= 1.0 - 0.25 * line(UV.x, 0.96, 0.03) * detail(UV, 0.4);
	} else if (kind == WINDOW) {
		float high = clamp(UV.y / max(UV2.y, 1.0), 0.0, 1.0);
		result = mix(sky_low, sky_high, sqrt(high));
		// A few lights of the town outside.
		vec2 cell = floor(UV / vec2(0.21, 0.26));
		float roofs = 0.10 + 0.16 * random(vec2(floor(UV.x / 4.0), 5.0));
		result = mix(result, vec3(0.012, 0.014, 0.02), step(high, roofs));
		result += vec3(1.0, 0.72, 0.4) * 0.35 * step(high, roofs) * step(0.80, random(cell)) * step(0.35, fract(UV.x / 0.21)) * step(0.4, fract(UV.y / 0.26)) * detail(UV, 0.4);
		float bars = max(line(UV.x, 3.4, 0.16), line(UV.y, 3.0, 0.11));
		result = mix(result, color * lit, bars);
	} else if (kind == BANNER) {
		// UV runs from 0 to 1. The team's crest over a stripe, with a darker hem.
		vec2 centered = (UV - vec2(0.5, 0.40)) * vec2(1.25, 1.95) + 0.5;
		float badge = texture(crest, clamp(centered, 0.0, 1.0)).a;
		float ink = (color.r + color.g + color.b) > 1.3 ? 0.03 : 0.85;
		result = mix(color, vec3(ink), badge * 0.9);
		result = mix(result, vec3(ink), step(0.74, UV.y) * step(UV.y, 0.79));
		if (has_banner) {
			vec4 own = texture(banner, UV);
			result = mix(color, own.rgb, own.a);
		}
		result *= lit * (0.85 + 0.25 * sin(UV.x * 9.0 + UV2.y));
	} else if (kind == TITLE) {
		// Eight banners share one picture of white words.
		float ink = (color.r + color.g + color.b) > 1.3 ? 0.03 : 0.9;
		result = mix(color, vec3(ink), texture(titles, UV).a) * lit * (0.9 + 0.2 * sin(UV.x * 72.0 + UV2.y));
	} else if (kind == MURAL) {
		vec4 paint = texture(mural, UV);
		if (UV2.y < 0.5 && paint.a < 0.5) {
			discard;
		}
		float worn = mix(0.9, 1.06, texture(grain, UV * vec2(2.0, 0.6)).r);
		result = mix(color, paint.rgb, UV2.y < 0.5 ? 1.0 : paint.a) * max(lit, vec3(0.55)) * worn;
	} else if (kind == FABRIC) {
		// The cloth lets some of the sky through and spreads the light of the lamps.
		result = surface_color(kind, UV, color) * (lit * 0.95 + 0.05 * light_tint + sky_high * 0.7);
	} else if (kind == PORTAL) {
		result = color * mix(0.42, 0.13, clamp(UV.y / 2.4, 0.0, 1.0));
	} else if (kind == GLOW) {
		result = color * UV2.y;
	} else {
		result = surface_color(kind, UV, color) * lit;
	}
	ALBEDO = result;
}