uniform bool fade_near_camera = false;

// Screen-space dithering keeps depth writes and existing cutouts.
bool near_camera_discard(float view_depth, vec2 pixel, float clear_depth, float solid_depth) {
	float coverage = smoothstep(clear_depth, solid_depth, view_depth);
	float rank = fract(52.9829189 * fract(dot(floor(pixel), vec2(0.06711056, 0.00583715))));
	return coverage <= rank;
}
