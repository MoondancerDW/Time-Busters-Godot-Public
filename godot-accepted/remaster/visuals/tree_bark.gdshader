shader_type spatial;
render_mode diffuse_burley, specular_disabled;

#include "res://remaster/visuals/foliage_camera_fade.gdshaderinc"

uniform vec4 bark_tint : source_color = vec4(0.47, 0.34, 0.23, 1.0);
uniform float ambient_floor = 0.18;
varying float tree_phase;

void vertex() {
	tree_phase = fract(dot(MODEL_MATRIX[3].xz, vec2(0.173, 0.629)));
}

// Bark plates wrap around the entire cylinder. Each lifts off on a different
// side; the narrow ochre lip and dark fissure are part of the same grain.
vec2 plate_seed(vec2 cell) {
	cell.x = mod(cell.x, 15.0);
	vec3 p = fract(vec3(cell.xyx) * vec3(.1031, .1030, .0973));
	p += dot(p, p.yzx + 33.33);
	return fract((p.xx + p.yz) * p.zy);
}

void fragment() {
	float turn = (UV.x + tree_phase) * TAU;
	float axis = UV.y * 48.0 + tree_phase * 5.0;
	float warp = .21 * sin(axis*.82 + 2.0*turn) + .11 * sin(axis*1.8 - 3.0*turn) + .045 * sin(axis*4.7 + 4.0*turn);
	vec2 p = vec2((UV.x + tree_phase)*15.0 + warp, axis + .27*sin(turn*3.0 + axis*.37));
	vec2 cell = floor(p);
	vec2 uv = fract(p);
	float first = 8.0;
	float second = 8.0;
	vec2 first_dir = vec2(0.0);
	vec2 second_dir = vec2(0.0);
	float shade = .5;
	for (int y=-1; y<=1; y++) {
		for (int x=-1; x<=1; x++) {
			vec2 offset = vec2(float(x), float(y));
			vec2 seed = plate_seed(cell + offset);
			vec2 delta = uv - (offset + .14 + seed*.72);
			float dist = dot(delta,delta);
			if (dist < first) {
				second = first;
				second_dir = first_dir;
				first = dist;
				first_dir = delta;
				shade = seed.y;
			} else if (dist < second) {
				second = dist;
				second_dir = delta;
			}
		}
	}
	float edge = (second-first) / max(.12, 2.0*length(second_dir-first_dir));
	float aa = max(.008, .5*fwidth(p.x) + .24*fwidth(p.y));
	float groove = 1.0-smoothstep(.014-aa, .060+aa, edge);
	float lifted = smoothstep(.024-aa, .087+aa, edge) * (1.0-smoothstep(.10,.24+aa,edge));
	float lip = lifted * clamp(.4 + (second_dir.x-first_dir.x)*.9, 0.0, 1.0);
	float grain = sin(p.x*23.0 + 2.0*sin(axis*2.9 + turn*4.0) + 1.3*sin(p.y*5.7 - turn*2.0));
	float grain_fade = 1.0-smoothstep(.065,.20,fwidth(p.x));
	if (fade_near_camera && !IN_SHADOW_PASS && near_camera_discard(-VERTEX.z, FRAGCOORD.xy, 0.52, 1.20)) {
		discard;
	}
	float scratch = smoothstep(.38,.97,grain) * grain_fade * (.56+.44*sin(axis*4.1-turn*7.0));
	float patch = .5 + .5*sin(turn*6.0 + axis*.92 + sin(axis*1.36));
	vec3 tint = bark_tint.rgb;
	vec3 plate = tint * mix(.75,1.30,shade) * mix(.92,1.07,patch);
	plate *= 1.0 + (scratch-.35)*.18;
	plate = mix(plate, tint*vec3(.40,.35,.30), groove*.90);
	plate += tint*vec3(.46,.38,.28)*lip;
	float relief = (1.0-smoothstep(.015,.15+aa,edge)) * (1.0-smoothstep(.09,.30,aa));
	vec2 slope = vec2(second_dir.x-first_dir.x, (second_dir.y-first_dir.y)*.36)*relief;
	NORMAL_MAP = normalize(vec3(slope*.39,1.0))*.5+.5;
	ALBEDO = plate;
	EMISSION = plate * ambient_floor;
	ROUGHNESS = .95;
}

