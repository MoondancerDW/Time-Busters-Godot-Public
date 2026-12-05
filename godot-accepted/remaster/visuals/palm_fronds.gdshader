shader_type spatial;
render_mode cull_disabled;

#include "res://remaster/visuals/foliage_camera_fade.gdshaderinc"

uniform bool use_lighting = true;
void vertex() {
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float gust = sin(TIME * 1.45 + world.x * 1.2 + world.z * 1.6);
	VERTEX.xz += vec2(.009, .005) * gust;
	VERTEX.y += .007 * sin(TIME * 2.2 + world.x * 3.1);
}
void fragment() {
	if (!IN_SHADOW_PASS && near_camera_discard(-VERTEX.z, FRAGCOORD.xy, 0.52, 1.20)) {
		discard;
	}
	ALBEDO = COLOR.rgb;
	ROUGHNESS = .92;
	if (!use_lighting) {
		EMISSION = COLOR.rgb;
		ALBEDO = vec3(0.);
	}
}