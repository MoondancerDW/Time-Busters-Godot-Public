shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, shadows_disabled;

uniform vec4 base_color : source_color = vec4(0.19, 0.44, 0.37, 1.0);
uniform vec4 foam_color : source_color = vec4(0.78, 0.95, 0.91, 1.0);
uniform float flow_speed = 1.0;
uniform float run_length = 4.0;
uniform float phase_seconds = 0.0;

void fragment() {
	float bank = smoothstep(0.0, 0.085, min(UV.x, 1.0 - UV.x));
	float ends = smoothstep(0.0, 0.055, UV.y) * (1.0 - smoothstep(0.89, 1.0, UV.y));
	float distance_down = UV.y * run_length;
	float flowing = distance_down * 7.0 - phase_seconds * flow_speed * 6.0;
	float lanes = UV.x * 19.0 + sin(flowing * 0.36) * 0.6;
	float drifting = sin(flowing + sin(lanes * 0.39) * 1.4);
	float spray = sin(lanes + sin(UV.x * 57.0 + flowing * 0.28) * 0.35);
	float bright = smoothstep(0.31, 0.99, drifting * 0.52 + spray * 0.56);
	ALBEDO = mix(base_color.rgb * (0.83 + 0.15 * drifting), foam_color.rgb, bright * 0.22);
	ALPHA = 0.82 * bank * ends;
}
