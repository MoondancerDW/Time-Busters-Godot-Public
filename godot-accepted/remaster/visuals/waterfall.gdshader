shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, shadows_disabled;

uniform float phase_seconds;
uniform vec2 downhill = vec2(0.7,-0.7);
uniform vec2 outer_banks[12];
uniform vec2 flow_bounds;
uniform vec2 elevations = vec2(-0.2,3.8);
uniform vec3 body : source_color = vec3(0.21,0.53,0.52);
uniform vec3 foam : source_color = vec3(0.83,0.95,0.88);
uniform sampler2D scene_color : hint_screen_texture, filter_linear, repeat_disable;
varying vec3 world;

float hash21(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}
float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f*f*(3.0-2.0*f);
	return mix(mix(hash21(i), hash21(i+vec2(1,0)), f.x),
		mix(hash21(i+vec2(0,1)), hash21(i+1.0), f.x), f.y);
}
void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
}
void fragment() {
	vec2 across = vec2(-downhill.y,downhill.x);
	float lateral = dot(world.xz,across);
	float below_lip = max(elevations.y-world.y, 0.0);
	// Continuity comes from world coordinates. Each source quad has repeating UVs.
	float path = dot(world.xz,downhill) + sqrt(1.0+below_lip*1.8)*1.5;
	float t = phase_seconds;
	float warp = noise2(vec2(lateral*3.2, path*1.7-t*2.4)) - 0.5;
	float sheets = noise2(vec2(lateral*12.0+warp*1.6,path*2.8-t*4.5));
	float thin = noise2(vec2(lateral*38.0+warp*2.8,path*5.8-t*9.0));
	float breakup = noise2(vec2(lateral*6.5,path*8.0-t*10.2));
	float impact = 1.0 - smoothstep(0.02,0.35,world.y-elevations.x);
	float froth = smoothstep(0.42,0.84,0.62*sheets + 0.38*thin + impact*0.26);
	float detail = 1.0-smoothstep(0.34,1.2,fwidth(lateral*30.0));
	froth = mix(0.28+impact*0.20,froth,detail);
	vec2 distortion = vec2(warp,sheets-0.5)*0.005;
	vec3 transmission = texture(scene_color,clamp(SCREEN_UV+distortion,vec2(0.003),vec2(0.997))).rgb;
	vec3 water = mix(body,transmission,0.25+0.22*(1.0-sheets));
	water += body*(0.13*sheets);
	ALBEDO = mix(water,foam,clamp(froth*(0.62+0.32*breakup),0.0,0.96));
	float along = dot(world.xz,downhill)-world.y;
	float row = clamp((along-flow_bounds.x)/max(flow_bounds.y-flow_bounds.x,0.01),0.0,1.0)*11.0;
	int i = min(int(row),10);
	vec2 banks = mix(outer_banks[i],outer_banks[i+1],row-float(i));
	float width = min(lateral-banks.x,banks.y-lateral);
	float edge = smoothstep(-0.025,0.065+0.065*breakup,width);
	float foot = smoothstep(-0.075,0.11+breakup*0.08,world.y-elevations.x);
	ALPHA = clamp(0.40+0.32*sheets+0.26*froth,0.0,0.94)*edge*foot;
}

