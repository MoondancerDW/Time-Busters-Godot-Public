shader_type spatial;
render_mode cull_disabled, specular_disabled;

#include "res://remaster/visuals/foliage_camera_fade.gdshaderinc"

uniform float ambient_floor = 0.21;
uniform vec3 low_needles = vec3(0.033, 0.112, 0.053);
uniform vec3 high_needles = vec3(0.125, 0.272, 0.113);
varying vec2 crown_seed;

void vertex() {
	crown_seed = INSTANCE_CUSTOM.rg;
	vec3 center = MODEL_MATRIX[3].xyz;
	float gust = sin(dot(center.xz,vec2(0.43,0.38)) + TIME*1.44);
	VERTEX.x += UV.y*UV.y*.038*gust;
	VERTEX.z += UV.y*UV.y*.031*sin(TIME*1.25 + crown_seed.x);
}

void fragment() {
	float height = UV.y;
	float stem = .5 + .016*sin(height*5.0 + crown_seed.x*6.0);
	float from_stem = abs(UV.x-stem);
	float side = UV.x<stem ? 0.0 : 1.0;
	float coverage = 1.0-smoothstep(.005,.010,from_stem);
	float lightness = .19;
	float edge_aa = max(.0012, fwidth(height)*.55);
	// Each bough droops away from the trunk and carries its own small fans
	// of needles. Neighbouring cards have different branch lengths and tips.
	for (int branch=0; branch<10; branch++) {
		float i = float(branch);
		float seed = fract(sin(i*17.1 + crown_seed.x*31.8 + side*8.3)*251.73);
		float root = .16 + i*.091 + .020*(seed-.5);
		float width = max(.013,(1.07-root)*(.38+.12*seed));
		if (height>root+.093 || height<root-.205 || from_stem>=width) { continue; }
		float along = from_stem / width;
		float phase = seed*6.0 + i;
		float rib = root-.115*along*along*max(.30,1.0-root)+.010*sin(along*12.0+phase);
		float crown_scale = max(.38, 1.08-root);
		float twig_width = mix(.008,.0025,along)*crown_scale;
		float rib_coverage = 1.0-smoothstep(twig_width, twig_width+edge_aa, abs(height-rib));
		float cover = rib_coverage;
		float needle_tone = .25 + along*.28;
		// Two overlapping fans per segment grow diagonally out of the bough.
		// Small transparent gaps keep the crown permeable from player distance.
		float fans = 6.0 + floor(5.0*(1.0-root));
		float segment = along*fans;
		for (int previous=0; previous<=1; previous++) {
			float node = floor(segment)-float(previous);
			float run = (segment-node)/1.47;
			if (node<0.0 || run>1.0) { continue; }
			float fan_seed = fract(sin(node*19.37 + phase*3.54)*249.31);
			float reach = (.030+.041*fan_seed)*crown_scale*(1.0-.58*along);
			float radius = (.011+.013*fan_seed)*crown_scale*(.19+sin(run*PI)*.81);
			for (int wing=0; wing<2; wing++) {
				float direction = wing==0 ? -1.0 : 1.0;
				float axis = rib + direction*reach*(.12+.88*run)*(wing==0 ? .91 : 1.12);
				float slope = (height-axis) / max(radius,.001);
				float barb = .64 + .36*sin(run*27.0+phase+abs(slope)*1.55);
				float sprig = 1.0-smoothstep(radius*barb, radius*barb+edge_aa, abs(height-axis));
				if (sprig>cover) {
					cover = sprig;
					needle_tone = .27 + .22*fan_seed + .25*run + .13*along + .15*max(direction,0.0) - .10*abs(slope);
				}
			}
		}
		cover *= 1.0-smoothstep(.94,1.0,along);
		if (cover>coverage) {
			coverage = cover;
			lightness = clamp(needle_tone, .12,.98);
		}
	}
	if (fade_near_camera && !IN_SHADOW_PASS && near_camera_discard(-VERTEX.z, FRAGCOORD.xy, 0.52, 1.20)) {
		discard;
	}
	ALPHA = coverage;
	ALPHA_SCISSOR_THRESHOLD = .46;
	ALBEDO = mix(low_needles,high_needles,lightness);
	EMISSION = ALBEDO*ambient_floor;
	ROUGHNESS = 1.0;
}

