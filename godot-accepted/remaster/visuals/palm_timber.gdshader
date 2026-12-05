shader_type spatial;
// The closed trunk geometry is wound inward. Culling its front faces
// keeps a camera inside the trunk from losing sight of the player.
render_mode cull_front;

uniform bool use_lighting = true;

void fragment() {
	vec3 tint = COLOR.rgb * vec3(0.68, 0.65, 0.58);
	ROUGHNESS = 0.92;
	SPECULAR = 0.12;
	if (use_lighting) {
		ALBEDO = tint;
	} else {
		ALBEDO = vec3(0.0);
		EMISSION = tint;
	}
}
