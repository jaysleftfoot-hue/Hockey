shader_type spatial;
// Draws the ice and its markings. Distances below are in feet, measured from centre ice.

uniform vec3 ice_color : source_color = vec3(0.66, 0.73, 0.79);
uniform vec3 red : source_color = vec3(0.72, 0.05, 0.13);
uniform vec3 blue : source_color = vec3(0.07, 0.20, 0.50);
uniform vec3 crease_color : source_color = vec3(0.42, 0.70, 0.88);
// The home team's badge at centre ice: white on a clear background.
uniform sampler2D badge : filter_linear_mipmap_anisotropic, repeat_disable, hint_default_transparent;
uniform vec3 badge_color : source_color = vec3(0.1, 0.2, 0.5);
// A full-colour picture to use instead.
uniform sampler2D picture : source_color, filter_linear_mipmap_anisotropic, repeat_disable, hint_default_transparent;
uniform bool has_picture = false;
// The playoff art, 22 feet wide and 16 high, painted twice between the blue lines: on the near side,
// facing the TV camera, and in the opposite corner, turned round to face the other way.
uniform sampler2D event_art : source_color, filter_linear_mipmap_anisotropic, repeat_disable, hint_default_transparent;
// The one for centre ice, with the home team's logo in it. Square, 29.6 feet wide.
uniform sampler2D event_middle : source_color, filter_linear_mipmap_anisotropic, repeat_disable, hint_default_transparent;
uniform bool has_event = false;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap_anisotropic, hint_default_white;

varying vec2 feet;

void vertex() {
	feet = VERTEX.xz / 0.3048;
}

// 1 inside the shape (d < 0), 0 outside, with a smooth edge.
float fill(float d) {
	float w = fwidth(d);
	return 1.0 - smoothstep(-w, w, d);
}

float stroke(float d, float width) {
	return fill(abs(d) - width * 0.5);
}

// The playoff art laid over the color of the ice. `at` goes from -0.5 to 0.5 across it.
vec3 paint_event(vec3 color, sampler2D what, vec2 at) {
	vec4 art = texture(what, clamp(at + 0.5, 0.0, 1.0));
	return mix(color, art.rgb * 0.8, art.a * step(max(abs(at.x), abs(at.y)), 0.5) * 0.92);
}

// Thin skate marks running one way across the ice.
float scratches(vec2 p, float angle, float size) {
	vec2 along = vec2(cos(angle), sin(angle));
	vec2 q = vec2(dot(p, along), dot(p, vec2(-along.y, along.x)));
	q.y += sin(q.x * 0.11 + angle * 7.0) * 1.5;
	float n = texture(grain, q * vec2(0.006, 0.21) * size).r;
	return smoothstep(0.66, 0.80, n);
}

void fragment() {
	// Trim the plane to the rink's rounded corners (slightly oversized, hidden by the boards).
	vec2 corner = max(abs(feet) - vec2(72.0, 14.5), 0.0);
	if (length(corner) > 28.2) {
		discard;
	}

	// The rink is symmetrical, so draw one quarter and mirror it.
	vec2 p = abs(feet);
	float center = length(p);
	float end_dot = length(p - vec2(69.0, 22.0));
	float neutral_dot = length(p - vec2(20.0, 22.0));
	float crease = max(max(length(p - vec2(89.0, 0.0)) - 6.0, p.y - 4.0), p.x - 89.0);

	vec3 color = ice_color;
	float logo = texture(badge, clamp(feet / 24.0 + 0.5, 0.0, 1.0)).a * fill(center - 12.0);
	vec4 painted = texture(picture, clamp(feet / 24.0 + 0.5, 0.0, 1.0));
	if (has_event) {
		// The middle stays clear for the big one, which goes on last.
	} else if (has_picture) {
		color = mix(color, painted.rgb * 0.8, painted.a * fill(center - 12.0) * 0.9);
	} else {
		color = mix(color, badge_color, logo * 0.85);
	}
	if (has_event) {
		vec2 half_turn = feet.y > 0.0 ? feet : -feet;
		color = paint_event(color, event_art, (half_turn - vec2(12.7, 32.2)) / vec2(22.0, 16.0));
	}
	color = mix(color, crease_color, fill(crease));
	color = mix(color, red, stroke(crease, 0.3));
	color = mix(color, red, stroke(p.x - 89.0, 0.4));
	color = mix(color, blue, stroke(p.x - 25.5, 1.0));
	color = mix(color, red, stroke(p.x, 1.0) * (1.0 - fill(center - 12.6)));
	if (has_event) {
		color = paint_event(color, event_middle, feet / 29.6);
	}
	color = mix(color, blue, stroke(center - 15.0, 0.4));
	color = mix(color, has_event ? ice_color : blue, stroke(center - 0.7, 0.25) * float(has_event));
	color = mix(color, blue, fill(center - 0.6));
	color = mix(color, red, stroke(end_dot - 15.0, 0.4));
	color = mix(color, red, fill(end_dot - 1.0));
	color = mix(color, red, fill(neutral_dot - 1.0));

	float marks = max(max(scratches(feet, 0.35, 1.0), scratches(feet, 2.1, 1.25)), scratches(feet, 1.2, 0.8));
	float cloudy = texture(grain, feet * 0.013).r;
	// Paint sits under the ice, so scratches and frost show on top of it.
	color = mix(color, vec3(0.78, 0.83, 0.87), marks * 0.09 + cloudy * 0.10);

	ALBEDO = color * mix(0.92, 1.0, cloudy);
	ROUGHNESS = mix(0.04, 0.14, cloudy) + marks * 0.25;
	SPECULAR = 0.9;
}
