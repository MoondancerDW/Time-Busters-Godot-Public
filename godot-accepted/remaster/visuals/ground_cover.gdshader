shader_type spatial;
render_mode cull_disabled, specular_disabled;

uniform vec4 roots : source_color = vec4(0.25, 0.38, 0.14, 1.0);
uniform vec4 leaves : source_color = vec4(0.42, 0.55, 0.24, 1.0);
uniform float ambient_floor = 0.14;
varying float blend_seed;

void vertex() {
	vec3 base = MODEL_MATRIX[3].xyz;
	float breeze = sin(dot(base.xz, vec2(1.05, 0.47)) - TIME * 1.7);
	float gust = sin(dot(base.xz, vec2(0.27, -0.36)) + TIME * 0.73 + INSTANCE_CUSTOM.r);
	VERTEX.xz += vec2(0.022, 0.009) * UV.y * UV.y * (breeze * 0.63 + gust * 0.37);
	blend_seed = INSTANCE_CUSTOM.g;
}

void fragment() {
	float ridge = 1.0 - abs(UV.x * 2.0 - 1.0);
	float tint = smoothstep(0.02, 0.93, UV.y) * (0.71 + 0.20 * blend_seed + 0.09 * ridge);
	ALBEDO = mix(roots.rgb, leaves.rgb, tint);
	EMISSION = ALBEDO * ambient_floor;
	ROUGHNESS = 1.0;
}
