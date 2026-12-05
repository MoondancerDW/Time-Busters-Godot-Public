shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

#include "res://remaster/visuals/moon_stone_light.gdshaderinc"
uniform sampler2D carving : source_color, filter_linear_mipmap_anisotropic, repeat_disable;

void vertex() {
	stone_point = VERTEX;
}

void fragment() {
	vec2 plane = beam_plane(stone_point - aperture);
	float radius = length(plane) / radii.x;
	float t = phase_seconds + phase_offset;
	// Dark cuts in the original UV atlas define the luminous spiral.
	float grain = dot(texture(carving, UV).rgb, vec3(0.299, 0.587, 0.114));
	if (!OUTPUT_IS_SRGB) { grain = pow(max(grain, 0.0), 1.0 / 2.2); }
	float carve = 1.0 - smoothstep(0.20, 0.34, grain);
	float light = (1.0 - smoothstep(0.78, 1.0, radius));
	float trace = 0.85 + 0.15 * cos(6.0 * radius - t * 1.7);
	ALBEDO = mix(vec3(0.30, 0.54, 0.98), vec3(0.68, 0.99, 1.0), carve);
	ALPHA = light * (0.10 + 0.84 * carve) * trace;
}
