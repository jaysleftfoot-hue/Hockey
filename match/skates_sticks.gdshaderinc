// The artwork on skates and sticks, placed by where each point sits on the model at rest (see tools/players/skate.py and stick.py).
// Include after surface.gdshaderinc and material.gdshaderinc.

// 0 = none, 1 = boot, 2 = boot trim, 3 = blade holder, 4 = steel, 5 = stick, 6 = goalie stick, 7 = tape.
uniform int artwork = 0;
// Where the blade is taped: 0 = all of it, 1 = towards the toe, 2 = the middle, 3 = in strips with gaps.
uniform int tape_pattern = 0;
// Whether the grip is wound with a second, dark roll.
uniform bool wound_grip = false;

// How far a goalie's blade is turned up from a skater's, in radians (GOALIE_TILT in stick.py).
uniform float blade_tilt = 0.0;

// Where a point is on the blade: (forward from the heel, up from the ice).
vec2 on_blade(vec3 place) {
	vec2 spot = vec2(-0.9275 - place.z, place.y + 0.9946);
	float c = cos(blade_tilt);
	float s = sin(blade_tilt);
	return vec2(spot.x * c + spot.y * s, spot.y * c - spot.x * s);
}

// Carbon fibre, seen as a fine diagonal weave until it is too small to make out.
float weave(vec2 spot, float size) {
	vec2 cell = spot / size;
	float strand = step(0.5, fract(cell.x + cell.y)) * 0.6 + step(0.5, fract(cell.x - cell.y)) * 0.4;
	return mix(strand, 0.5, smoothstep(0.25, 0.7, max(fwidth(cell.x), fwidth(cell.y)) * 1.5));
}

// Slanted bars. amount is how much of the space they fill.
float bars(float along, float size, float amount) {
	float x = along / size;
	float blur = clamp(fwidth(x), 0.001, 0.5);
	float edge = abs(fract(x) - 0.5) * 2.0;
	return mix(1.0 - smoothstep(amount - blur, amount + blur, edge), amount, smoothstep(0.25, 0.5, blur)) * step(0.02, amount);
}

float dot_at(vec2 spot, vec2 middle, float size) {
	float away = length(spot - middle);
	float blur = fwidth(away);
	return 1.0 - smoothstep(size - blur, size + blur, away);
}

// Staggered dots that grow until they fill the space. amount goes from 0 to 1.
float dots(vec2 spot, float size, float amount) {
	vec2 cell = spot / size;
	float blur = clamp(max(fwidth(cell.x), fwidth(cell.y)), 0.01, 0.5);
	cell.x += 0.5 * mod(floor(cell.y), 2.0);
	float reach = amount * 0.78;
	float round_dots = 1.0 - smoothstep(reach - blur, reach + blur, length(fract(cell) - 0.5));
	return mix(round_dots, amount, smoothstep(0.25, 0.5, blur)) * step(0.02, amount);
}

// accent is the team's colour. finish is (roughness, metalness, clear coat, height in metres).
void decorate(vec3 place, vec3 accent, inout vec3 paint, inout vec4 finish) {
	float side = abs(place.x) - 0.125;
	float height = place.y;
	// How far forward of the back of the steel.
	float ahead = 0.105 - place.z;
	// How far round the leg, in metres.
	float around = atan(side, place.z - 0.015) * 0.055;
	const vec3 silver = vec3(0.50, 0.52, 0.55);
	// The seam under the padded collar, which climbs towards the back.
	float seam = height - 0.2150 - 0.13 * place.z;
	if (artwork == 1) {
		vec2 flat_out = vec2(ahead + abs(side), height);
		float fibre = weave(flat_out, 0.0052);
		// Glossy carbon, lighter towards the top like the clear coat on a real shell.
		paint *= mix(0.45, 2.1, fibre) * mix(0.8, 1.5, smoothstep(0.08, 0.21, height));
		// A cup round the heel in the team's colour, which breaks up into dots over the ankle and along the sole.
		float cup = length(vec2((ahead - 0.010) / 0.125, (height - 0.075) / 0.100));
		float colour = dots(flat_out, 0.0068, 1.0 - smoothstep(0.62, 1.30, cup));
		paint = mix(paint, accent * mix(0.88, 1.06, fibre), colour);
		finish.a += 0.0002 * colour;
		// The padded collar is soft, dull and sewn on.
		float collar = smoothstep(0.0, 0.001, seam);
		paint = mix(paint, vec3(0.022), collar);
		finish.r = mix(finish.r, 0.85, collar);
		finish.b *= 1.0 - collar;
		finish.a += 0.0012 * collar;
		float thread = stitch(seam - 0.0040, around);
		paint = mix(paint, vec3(0.13), thread);
		finish.a += 0.0004 * thread;
	} else if (artwork == 2) {
		if (height > 0.19 && place.z > 0.055) {
			// The tendon guard is sewn down along the collar's seam, and its tip is in the team's colour.
			float thread = stitch(seam - 0.0040, around);
			paint = mix(paint, vec3(0.13), thread);
			paint = mix(paint, accent, dots(vec2(side, height), 0.0068, smoothstep(0.268, 0.318, height)));
			finish.a += 0.0004 * thread;
		} else if (height > 0.225 && place.z < -0.046) {
			// A badge on the tongue, above cushioned ribs.
			vec2 out_of = abs(vec2(side, height - 0.292)) - vec2(0.0150, 0.0060);
			float badge = length(max(out_of, 0.0)) + min(max(out_of.x, out_of.y), 0.0) - 0.0040;
			float inside = 1.0 - smoothstep(-0.0004, 0.0004, badge);
			paint = mix(paint, mix(accent, vec3(0.02), band(badge, -0.0026, -0.0014)), inside);
			finish.r = mix(0.70, 0.40, inside);
			finish.b = 0.0;
			finish.a += 0.0009 * abs(sin(height * 520.0)) * step(height, 0.276) + 0.0005 * inside;
		} else {
			// A double row of stitches along the edge of the toe cap.
			float over = atan(side, height - 0.080) * 0.045;
			float sewn = stitch(ahead - 0.2525, over) + stitch(ahead - 0.2560, over);
			sewn = min(sewn * step(0.068, height), 1.0);
			paint = mix(paint, vec3(0.12), sewn);
			finish.a += 0.0004 * sewn;
		}
	} else if (artwork == 3 && height < 0.12) {
		// Rivets along both flanges, then the black trigger that lets go of the steel.
		vec2 spot = vec2(ahead, height);
		float copper = max(dot_at(spot, vec2(0.0360, 0.0848), 0.0021), dot_at(spot, vec2(0.2120, 0.0525), 0.0021));
		float dark = max(max(dot_at(spot, vec2(0.0560, 0.0814), 0.0019), dot_at(spot, vec2(0.0760, 0.0778), 0.0019)), dot_at(spot, vec2(0.0980, 0.0738), 0.0019));
		dark = max(dark, max(max(dot_at(spot, vec2(0.2360, 0.0540), 0.0019), dot_at(spot, vec2(0.2600, 0.0555), 0.0019)), dot_at(spot, vec2(0.2840, 0.0569), 0.0019)));
		paint = mix(paint, vec3(0.62, 0.30, 0.16), copper);
		finish.g = mix(finish.g, 0.8, copper);
		float slot = 1.0 - smoothstep(0.0054, 0.0060, length(vec2(max(abs(ahead - 0.066) - 0.0075, 0.0), height - 0.040)));
		dark = max(dark, slot);
		paint = mix(paint, vec3(0.018), dark);
		// Three dots that shrink towards the toe.
		paint = mix(paint, accent, max(max(dot_at(spot, vec2(0.2420, 0.0385), 0.0046), dot_at(spot, vec2(0.2535, 0.0385), 0.0034)), dot_at(spot, vec2(0.2625, 0.0385), 0.0023)));
		paint *= 1.0 - 0.35 * band(height, 0.0150, 0.0172);
		finish.a -= 0.0010 * slot;
	} else if (artwork == 4 && height > 1.0) {
		// The wire in front of a goalie's face.
		paint = accent;
		finish.r = 0.3;
	} else if (artwork == 4 && height > 0.10) {
		// Dark metal eyelets.
		paint = vec3(0.13, 0.135, 0.145);
		finish.r = 0.45;
	} else if (artwork == 4) {
		// Black-coated steel with a bright ground edge.
		float ground = 1.0 - smoothstep(0.0042, 0.0050, height);
		float brushed = texture(grain, vec2(ahead * 9.0, height * 0.6)).r;
		paint = mix(vec3(0.085, 0.09, 0.10), vec3(0.60, 0.62, 0.65), ground) * mix(0.75, 1.2, brushed);
		finish.r = mix(0.38, 0.22, ground);
	} else if (artwork == 5 || artwork == 6) {
		// Along the shaft from the butt end, and across its wide side.
		float along = -0.7314 * height - 0.6820 * place.z;
		float across = 0.6820 * height - 0.7314 * place.z;
		float forward = on_blade(place).x;
		float up = on_blade(place).y;
		float blade = smoothstep(-0.035, 0.0, forward) * step(up, 0.12);
		float fibre = weave(vec2(along, across), 0.0075);
		paint *= mix(0.6, 1.7, fibre);
		float lean = along + 1.25 * across;
		if (artwork == 5) {
			// Team colour that breaks up into slanted bars and fades to black at both ends.
			float amount = smoothstep(0.30, 0.56, lean) * (1.0 - smoothstep(0.86, 1.14, lean));
			float colour = bars(lean, 0.026, min(amount * 1.6, 1.02));
			vec3 shade = accent * mix(1.0, 0.45, smoothstep(0.80, 1.10, lean)) * mix(0.90, 1.08, fibre);
			paint = mix(paint, shade, colour);
			float white = max(max(band(lean, 0.640, 0.652), band(lean, 0.659, 0.665)), max(band(lean, 0.905, 0.945), band(lean, 0.952, 0.960)));
			paint = mix(paint, vec3(0.72, 0.73, 0.75), white);
			paint = mix(paint, vec3(0.02), max(band(lean, 0.690, 0.735), band(lean, 0.742, 0.747)));
		} else {
			// A light paddle with a dark shoulder and team colour sweeping up from the heel.
			float paddle = smoothstep(0.618, 0.620, along) * step(-0.035, up);
			float lower = lean - 0.35 * across;
			vec3 light = mix(vec3(0.74, 0.75, 0.77), vec3(0.45, 0.46, 0.48), smoothstep(0.7, 1.2, along));
			vec3 panel = mix(light, vec3(0.02), 1.0 - smoothstep(0.700, 0.701, lower));
			panel = mix(panel, accent, max(band(lower, 0.708, 0.724), smoothstep(0.900, 0.901, lower)));
			panel = mix(panel, vec3(0.02), max(band(lower, 0.905, 0.912), smoothstep(1.150, 1.151, lower)));
			panel = mix(panel, light, max(band(lower, 0.985, 1.000), band(lower, 1.010, 1.016)));
			paint = mix(paint, panel, paddle * (1.0 - blade));
			paint = mix(paint, accent, bars(lean, 0.024, 0.55) * band(lean, 0.36, 0.55));
		}
		// Ripples spread over the blade's carbon from the heel.
		float ripple = length(vec2(forward + 0.030, up + 0.020));
		vec3 carbon = mix(vec3(0.025, 0.025, 0.028), vec3(0.115, 0.118, 0.125), bars(ripple, 0.0120, 0.40));
		paint = mix(paint, carbon, blade);
	} else if (artwork == 7) {
		float forward = on_blade(place).x;
		float up = on_blade(place).y;
		if (forward > -0.05 && up < 0.12) {
			// The blade may be taped in another colour, and pucks leave black marks on the middle of it.
			float marks = texture(grain, vec2(forward * 9.0, up * 30.0)).r * 0.6 + texture(grain, vec2(forward * 3.0, up * 3.0)).r * 0.4;
			float middle = smoothstep(0.02, 0.10, forward) * (1.0 - smoothstep(0.17, 0.26, forward));
			paint = accent * mix(1.0, 0.62, smoothstep(0.40, 0.72, marks) * middle);
			float from = tape_pattern == 1 ? 0.150 : (tape_pattern == 2 ? 0.070 : -0.05);
			float to = tape_pattern == 2 ? 0.205 : 1.0;
			float taped = band(forward + 0.15 * up, from, to);
			if (tape_pattern == 3) {
				taped = 1.0 - bars(forward + 0.15 * up, 0.034, 0.34);
			}
			paint = mix(vec3(0.030, 0.030, 0.034) * mix(0.7, 1.6, weave(vec2(forward, up), 0.0075)), paint, taped);
			finish.r = mix(0.35, finish.r, taped);
			finish.a += 0.0004 * taped;
		} else if (wound_grip) {
			float along = -0.7314 * height - 0.6820 * place.z;
			paint = mix(paint, vec3(0.03), bars(along + 0.35 * place.x, 0.030, 0.42));
		}
		// Creases pulled into the cloth.
		finish.a += 0.0003 * texture(grain, vec2(place.z * 3.0 + height * 3.0, height * 14.0)).r;
	}
}
