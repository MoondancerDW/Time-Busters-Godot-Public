shader_type spatial;
render_mode cull_disabled, blend_mix, depth_prepass_alpha;

uniform bool use_lighting = true;
uniform vec3 shelter_base;
uniform float shelter_scale = 1.0;
varying flat vec3 world_shelter_base;

void vertex() {
	world_shelter_base = (MODEL_MATRIX * vec4(shelter_base, 1.0)).xyz;
}

void fragment() {
	// Match the cylindrical walls and pitched roof of the shelter, allowing a
	// small margin for the reed overhang and roof finial.
	vec3 offset = (CAMERA_POSITION_WORLD - world_shelter_base) / shelter_scale;
	float roof_start = 0.355;
	float roof_top = 0.75;
	float roof_radius = 0.439 * (1.0 - clamp((offset.y - roof_start) / (roof_top - roof_start), 0.0, 1.0));
	float roof_blend = smoothstep(roof_start - 0.04, roof_start + 0.04, offset.y);
	float radius = mix(0.37, roof_radius, roof_blend) + 0.03;
	vec2 outside = vec2(length(offset.xz) - radius, max(-0.10 - offset.y, offset.y - roof_top));
	float signed_distance = length(max(outside, vec2(0.0))) + min(max(outside.x, outside.y), 0.0);
	float visibility = smoothstep(-0.04, 0.16, signed_distance);
	vec3 tint = COLOR.rgb * vec3(0.68, 0.65, 0.58);
	ROUGHNESS = 0.92;
	SPECULAR = 0.12;
	ALPHA = IN_SHADOW_PASS ? 1.0 : visibility;
	if (use_lighting) {
		ALBEDO = tint;
	} else {
		ALBEDO = vec3(0.0);
		EMISSION = tint;
	}
}
