shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled;

uniform vec4 zenith_color : source_color;
uniform vec4 horizon_color : source_color;
varying vec3 sky_direction;

void vertex() {
	sky_direction = VERTEX;
	// Each backdrop viewport uses its own camera, including split screen.
	POSITION = PROJECTION_MATRIX * vec4(mat3(VIEW_MATRIX) * VERTEX * 0.25, 1.0);
}

void fragment() {
	float altitude = normalize(sky_direction).y;
	float gradient = smoothstep(-0.10, 0.67, altitude);
	ALBEDO = mix(horizon_color.rgb, zenith_color.rgb, gradient);
}

