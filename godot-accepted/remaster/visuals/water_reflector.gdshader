shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;

uniform sampler2D pigmentation : source_color, hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 pigment_tint : source_color = vec4(1.0);
uniform bool vertex_colors = false;
uniform float alpha_cutoff = 0.0;
uniform float plane_height = 0.0;
varying float world_height;

void vertex() {
	world_height = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
}

void fragment() {
	if (world_height < plane_height - 0.015) {
		discard;
	}
	vec4 texel = texture(pigmentation, UV) * pigment_tint;
	if (texel.a < alpha_cutoff) {
		discard;
	}
	ALBEDO = texel.rgb * (vertex_colors ? COLOR.rgb : vec3(1.0));
}

