shader_type spatial;
render_mode unshaded,cull_disabled,blend_mix,depth_draw_never,shadows_disabled;
uniform float phase_seconds;
uniform vec3 foam : source_color = vec3(0.80,0.92,0.85);
void fragment(){
	vec2 p = UV*2.0-1.0;
	float r = length(p);
	float az = atan(p.y,p.x);
	float edge = 1.0-smoothstep(0.50,0.99,r);
	float swell = r+0.035*sin(az*5.0+phase_seconds*2.3)+0.022*sin(az*9.0-phase_seconds*3.2);
	float band = 0.5+0.5*sin(swell*26.0-phase_seconds*6.7);
	float air = 0.5+0.5*sin(p.x*26.0 + 4.0*sin(p.y*14.0+phase_seconds*3.2)-phase_seconds*4.2);
	ALBEDO=foam;
	ALPHA=edge*(0.17+0.33*band*band+0.22*air);
}
