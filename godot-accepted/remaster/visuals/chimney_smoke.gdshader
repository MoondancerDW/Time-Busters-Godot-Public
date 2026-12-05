shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;

uniform float phase_seconds;
varying float life;
varying float seed;
varying float visibility;

void vertex() {
	seed=INSTANCE_CUSTOM.g;
	life=fract(phase_seconds * (0.37 + 0.035*INSTANCE_CUSTOM.a) + INSTANCE_CUSTOM.r);
	float phase=phase_seconds*1.11 + 6.283185*(seed+INSTANCE_CUSTOM.a);
	float spread=life*life;
	vec3 offset=vec3((0.66+0.09*sin(phase))*spread, (1.35+2.2*INSTANCE_CUSTOM.b)*life,
				 (-0.22+0.15*cos(phase*0.83))*spread);
	float width=INSTANCE_CUSTOM.b*2.05 + 0.56*pow(life,0.88);
	vec3 right=normalize(INV_VIEW_MATRIX[0].xyz);
	vec3 up=normalize(INV_VIEW_MATRIX[1].xyz);
	VERTEX=offset + right*VERTEX.x*width + up*VERTEX.y*width*1.38;
	float eye_dist=distance(CAMERA_POSITION_WORLD,MODEL_MATRIX[3].xyz+offset);
	visibility=(1.0-smoothstep(15.0,32.0,eye_dist))*smoothstep(0.13,0.46,eye_dist);
}

void fragment() {
	vec2 p=UV*2.0-1.0;
	float theta=atan(p.y,p.x);
	float r=length(p)+0.10*sin(theta*3.0+seed*6.28+life*4.3)+0.065*sin(theta*5.0-life*4.9);
	float body=1.0-smoothstep(0.14,1.0,r);
	float density=smoothstep(0.0,0.075,life)*(1.0-smoothstep(0.20,1.0,life));
	ALBEDO=mix(vec3(0.245,0.257,0.251),vec3(0.615,0.640,0.648),0.30+0.57*life+0.12*p.y);
	ALPHA=body*density*visibility*0.46;
}
