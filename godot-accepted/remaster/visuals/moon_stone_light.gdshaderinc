uniform vec3 aperture;
uniform vec3 beam_axis = vec3(0.0, 1.0, 0.0);
uniform vec3 beam_right = vec3(1.0, 0.0, 0.0);
uniform float beam_length = 1.26;
uniform vec2 radii = vec2(0.52, 0.91);
uniform float phase_seconds;
uniform float phase_offset;
varying vec3 stone_point;

vec3 moon_colour(float warmth) {
	return mix(vec3(0.23, 0.47, 0.92), vec3(0.61, 0.95, 1.0), warmth);
}

vec2 beam_plane(vec3 relative) {
	return vec2(dot(relative, beam_right), dot(relative, cross(beam_axis, beam_right)));
}

// Harmonics wrap around the circumference without a texture seam.
float light_ribbons(float angle, float travel, float time) {
	float bend = 0.20 * sin(angle * 3.0 + travel * 2.9 - time * 0.47)
		+ 0.12 * sin(angle * 5.0 - travel * 3.1 + time * 0.31);
	float fine = 0.5 + 0.5 * cos(7.0 * (angle + bend) - travel * 1.8 + time * 0.29);
	float streak = 0.5 + 0.5 * cos(11.0 * angle - travel * 2.1 - time * 0.17 + bend);
	return 0.70 * pow(fine, 5.0) + 0.30 * pow(streak, 8.0);
}
