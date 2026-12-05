shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

uniform vec3 origin;
uniform sampler2D base_paint : source_color, filter_linear_mipmap_anisotropic;
varying vec3 casting;
varying vec4 paint;

float grain(vec3 p) {
	vec3 i = floor(p);
	vec3 t = fract(p);
	t = t * t * (3.0 - 2.0 * t);
	vec4 seed = dot(i, vec3(17.0, 59.0, 117.0)) + vec4(0.0, 59.0, 117.0, 176.0);
	vec4 a = fract(sin(seed) * 4375.18);
	vec4 b = fract(sin(seed + 17.0) * 4375.18);
	vec4 x = mix(a, b, t.x);
	return mix(mix(x.x, x.y, t.y), mix(x.z, x.w, t.y), t.z);
}

void vertex() {
	casting = VERTEX - origin;
	paint = COLOR;
}

void fragment() {
	float broad = grain(casting * 6.0);
	float fine = grain(casting * 36.0);
	float recess = smoothstep(0.72, 0.93, broad + fine * 0.07);
	vec3 old_gold = mix(vec3(0.73, 0.52, 0.20), vec3(0.91, 0.71, 0.32), broad);
	old_gold = mix(old_gold, vec3(0.26, 0.30, 0.17), recess * 0.16);
	// A chased collar follows the base around its full circumference.
	float angle = atan(casting.z, casting.x) * (8.0 / 3.14159265);
	float zig = abs(fract(angle) - 0.5) * 0.13;
	float collar = 1.0 - smoothstep(0.009, 0.021, abs(casting.y - (0.57 + zig)));
	float rails = 1.0 - smoothstep(0.006, 0.019, min(abs(casting.y - 0.54), abs(casting.y - 0.67)));
	vec3 engraved = old_gold * (0.95 + 0.07 * fine) * (1.0 - 0.30 * max(collar, rails));
	ALBEDO = engraved * clamp(texture(base_paint, UV).rgb / vec3(0.502), vec3(0.0), vec3(1.75)) * mix(vec3(0.64), paint.rgb, 0.52);
	METALLIC = mix(0.44, 0.22, recess);
	ROUGHNESS = 0.42 + 0.28 * broad + 0.13 * recess;
	SPECULAR = 0.72;
	EMISSION = ALBEDO * 0.24;
}
