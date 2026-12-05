shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

#include "res://remaster/visuals/moon_stone_light.gdshaderinc"
varying vec3 face_normal;

void vertex() {
	stone_point = VERTEX;
	face_normal = NORMAL;
	// This is a second pass over the original terrain triangles.
	vec4 clip = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	clip.z += 0.000025 * clip.w;
	POSITION = clip;
}

void fragment() {
	vec3 relative = stone_point - aperture;
	float travel = dot(relative, beam_axis) / beam_length;
	if (travel < 0.015 || travel > 1.47) { discard; }
	vec2 plane = beam_plane(relative);
	float radius = length(plane) / mix(radii.x, radii.y, travel);
	if (radius > 1.0) { discard; }
	float falloff = (1.0 - smoothstep(0.28, 1.0, radius)) * (1.0 - smoothstep(1.12, 1.47, travel));
	float facing = max(dot(normalize(face_normal), -beam_axis), 0.0);
	float streak = light_ribbons(atan(plane.y, plane.x), travel, phase_seconds + phase_offset);
	float caustic = pow(0.5 + 0.5 * cos(radius * 12.0 - streak * 2.7 - phase_seconds * 0.55), 5.0);
	ALBEDO = moon_colour(0.40 + 0.43 * caustic);
	ALPHA = (0.23 + 0.23 * caustic + 0.17 * streak) * falloff * facing;
}
