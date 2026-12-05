shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, shadows_disabled;
uniform float age;
uniform float strength=0.55;
varying float drop;
void vertex() {
	drop=UV2.y;
	if(drop>0.5){
		float seed=UV2.x;
		float angle=seed*43.11;
		float delay=fract(seed*23.1)*0.055;
		float t=max(0.0,age-delay);
		float launch=(0.65+1.1*strength)*(0.60+0.40*fract(seed*35.52));
		VERTEX.xz += vec2(cos(angle),sin(angle))*t*(0.13+0.42*strength)*(0.45+0.65*fract(seed*11.16));
		VERTEX.y += launch*t - 3.5*t*t;
	} else {
		VERTEX.xz *= 0.055+age*(0.36+0.38*strength);
	}
}
void fragment() {
	float alpha=0.0;
	if(drop>0.5){
		alpha=1.0-smoothstep(0.21,0.40,age);
	} else {
		float r=length(UV*2.0-1.0);
		float front=exp(-abs(r-0.78)*23.0);
		float inner=0.33*exp(-abs(r-0.49)*30.0);
		alpha=(front+inner)*(1.0-smoothstep(0.05,0.68,age));
	}
	ALBEDO=mix(vec3(0.33,0.66,0.67),vec3(0.86,0.98,0.96),drop*0.50+0.32);
	ALPHA=alpha*(0.54+strength*0.23);
}
