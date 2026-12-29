// Where hair and beards grow. The models store each point's place on the middle head: x across, y up, in metres.

// How far the hairline has moved back everywhere, and how far it has receded at the temples, in metres.
uniform float hairline = 0.0;
uniform float receding = 0.0;
// 0 = clean, 1 = stubble, 2 = heavy stubble, 3 = moustache, 4 = goatee, 5 = chin beard, 6 = short beard, 7 = full beard,
// 8 = scruff, 9 = moustache with stubble, 10 = trimmed beard.
uniform int beard_kind = 0;

// How far above the hairline a point is. stored is what the model keeps in blue.
float above_hairline(float stored, vec2 spot) {
	float temples = smoothstep(0.014, 0.040, abs(spot.x)) * smoothstep(1.800, 1.826, spot.y);
	// Nobody's hairline is a ruler's edge.
	float uneven = 0.0014 * sin(spot.x * 210.0 + hairline * 900.0) + 0.0009 * sin(spot.x * 530.0 + spot.y * 300.0 + receding * 400.0);
	return stored * 0.08 - 0.04 - hairline - receding * (0.30 + 0.70 * temples) + uneven;
}

// 1 on the lips.
float on_lips(vec2 spot) {
	float across = clamp(abs(spot.x) / 0.0262, 0.0, 1.0);
	float bow = 0.0010 * smoothstep(0.0045, 0.0, abs(spot.x));
	float half_height = (spot.y > 1.6940 ? 0.0084 - bow : 0.0100) * pow(1.0 - across * across, 0.62);
	return smoothstep(0.0012, -0.0012, abs(spot.y - 1.6940) - half_height) * smoothstep(1.0, 0.96, across);
}

// The part of the beard's area that a kind of beard covers.
float shaped(vec2 spot) {
	float side = abs(spot.x);
	// Hair comes right up to the lips and hangs over their edge a little.
	float skin = 1.0 - on_lips(vec2(spot.x * 1.04, 1.6940 + (spot.y - 1.6940) * 1.25));
	// Rounded at the top, towards the nose.
	float narrow = side + 1.3 * max(spot.y - 1.7030, 0.0);
	float lip = smoothstep(1.6930, 1.6985, spot.y) * smoothstep(0.040, 0.024, narrow);
	float mouth = smoothstep(0.039, 0.025, narrow) * smoothstep(1.640, 1.655, spot.y);
	float chin = smoothstep(0.031, 0.015, side) * smoothstep(1.6870, 1.6800, spot.y) * smoothstep(1.640, 1.654, spot.y);
	float corners = smoothstep(0.023, 0.0265, side) * smoothstep(0.036, 0.031, side) * smoothstep(1.683, 1.697, spot.y) * step(spot.y, 1.702);
	// Little grows under the lower lip, a bit more in the middle, and it thickens slowly towards the chin.
	float bare = mix(0.50, 0.72, smoothstep(0.001, 0.011, side)) * smoothstep(0.026, 0.013, side) * smoothstep(1.6700, 1.6810, spot.y) * step(spot.y, 1.690);
	skin *= 1.0 - bare;
	if (beard_kind == 3 || beard_kind == 9) {
		return max(lip, corners) * skin;
	} else if (beard_kind == 4) {
		return mouth * skin;
	} else if (beard_kind == 5) {
		return chin * skin;
	}
	return beard_kind == 0 ? 0.0 : skin;
}

// How thickly the beard grows from the model's soft edge, stored in green. A trimmed beard keeps lower on the cheeks and neck.
float grown(float stored) {
	float low = beard_kind == 10 || beard_kind == 8 ? 0.30 : (beard_kind == 7 ? 0.04 : 0.10);
	return smoothstep(low, beard_kind == 7 ? 0.75 : 1.0, stored);
}