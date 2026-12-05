shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

#include "res://remaster/visuals/moon_stone_light.gdshaderinc"

void vertex() {
	stone_point = VERTEX;
}

void fragment() {
	vec3 relative = stone_point - aperture;
	float t = clamp(dot(relative, beam_axis) / beam_length, 0.0, 1.0);
	vec2 plane = beam_plane(relative);
	float angle = atan(plane.y, plane.x);
	float time = phase_seconds + phase_offset;
	float streak = light_ribbons(angle, t, time);
	float core = exp(-6.0 * t);
	float fade = (1.0 - smoothstep(0.50, 1.0, t));
	float pulse = 0.94 + 0.06 * sin(time * 1.6 - 3.8 * t);
	// Optical path length approaches zero at a grazing ray. Attenuate the
	// silhouette there so the native polygon outline does not form a hard wall.
	vec3 towards_eye = normalize(CAMERA_POSITION_WORLD - stone_point);
	vec3 radial = normalize(plane.x * beam_right + plane.y * cross(beam_axis, beam_right));
	float thickness = smoothstep(0.015, 0.55, abs(dot(towards_eye, radial)));
	float strength = (0.12 + 0.62 * streak + 0.20 * core) * fade * pulse * thickness;
	ALBEDO = moon_colour(clamp(0.14 + 0.64 * streak + 0.28 * core, 0.0, 1.0));
	ALPHA = strength * (FRONT_FACING ? 0.70 : 0.38);
}
