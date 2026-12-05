shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never, blend_add;

uniform float phase_seconds = 0.0;
uniform vec4 ripple_tint : source_color = vec4(0.36, 0.76, 0.70, 1.0);
uniform vec4 glint_tint : source_color = vec4(0.79, 0.87, 0.63, 1.0);

varying vec3 world_position;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 position = world_position.xz;
	vec2 direction_a = vec2(0.81, 0.59);
	vec2 direction_b = vec2(-0.28, 0.96);
	float wave_a = dot(position, direction_a) * 8.4 - phase_seconds * 2.55;
	float wave_b = dot(position, direction_b) * 12.7 + phase_seconds * 1.67;
	float wave_c = dot(position, vec2(0.90, -0.43)) * 21.5 - phase_seconds * 2.21;
	vec2 slope = direction_a * cos(wave_a) * 0.17 + direction_b * cos(wave_b) * 0.10;
	slope += vec2(0.90, -0.43) * cos(wave_c) * 0.035;

	vec3 facing = normalize(cross(dFdx(world_position), dFdy(world_position)));
	facing *= facing.y < 0.0 ? -1.0 : 1.0;
	vec3 normal = normalize(facing + vec3(-slope.x, 0.0, -slope.y));
	vec3 view = normalize(CAMERA_POSITION_WORLD - world_position);
	float grazing = 1.0 - abs(dot(normal, view));
	vec3 lit_direction = normalize(vec3(0.34, 0.67, 0.45));
	vec3 half_vector = normalize(lit_direction + view);
	float sheen = pow(max(dot(normal, half_vector), 0.0), 24.0);
	float interference = smoothstep(1.0, 1.65, sin(wave_a) + sin(wave_b + 0.22 * sin(wave_c)));
	float alias_fade = 1.0 - smoothstep(0.3, 1.2, fwidth(wave_b));
	ALBEDO = mix(ripple_tint.rgb, glint_tint.rgb, sheen);
	ALPHA = alias_fade * (0.025 + interference * (0.08 + grazing * 0.15) + sheen * 0.20);
}
