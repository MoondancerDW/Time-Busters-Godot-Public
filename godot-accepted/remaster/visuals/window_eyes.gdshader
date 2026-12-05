shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;

uniform float clock_seconds = 0.0;
varying vec3 window_right;
varying vec3 window_up;

void vertex() {
	window_right = normalize((MODELVIEW_MATRIX * vec4(TANGENT,0.0)).xyz);
	window_up = normalize((MODELVIEW_MATRIX * vec4(BINORMAL,0.0)).xyz);
}

void fragment() {
	vec2 p = UV*2.0-1.0;
	float side = COLOR.g*2.0-1.0;
	float gate = COLOR.b;
	float moment = mod(clock_seconds-UV2.y+UV2.x*.5,UV2.x)-UV2.x*.5;
	// A fast downstroke, a brief hold, and a slower reopening.
	float closed = smoothstep(-.15,-.045,moment)*(1.0-smoothstep(.045,.21,moment));
	float cave = p.x*side;
	float seam = -.08 + cave*.055;
	float upper = mix(.74 + cave*mix(.19,.43,gate) - p.x*p.x*.13,seam,closed);
	float lower = mix(-.74 + p.x*p.x*.16,seam,closed);
	if (COLOR.r > .5) {
		if (p.y < upper && p.y > lower) { discard; }
		// A separate convex shell stays in front of the cornea at grazing angles.
		float lip = exp(-62.0 * min(abs(p.y-upper),abs(p.y-lower)));
		float crease = smoothstep(.013,.12,abs(p.y-seam));
		vec3 lid = mix(vec3(.029,.030,.053),vec3(.106,.097,.132),.35+.32*p.y);
		ALBEDO = lid*mix(.72,1.0,crease) + lip*.023;
	} else {
		vec2 gaze = clamp(vec2(dot(VIEW,window_right),dot(VIEW,window_up)),vec2(-.85),vec2(.85));
		vec2 iris_pos = (p - gaze*vec2(.27,.19) - vec2(-side*.04,-.015))*vec2(1.10,.96);
		float radial = length(iris_pos);
		float dome = sqrt(max(0.0,1.0-dot(p,p)));
		float brow = smoothstep(-.07,.30,upper-p.y);
		vec3 ivory = mix(vec3(.62,.54,.39),vec3(.93,.85,.65),dome*.78+brow*.17);
		ivory = mix(ivory,vec3(.84,.84,.73),gate*.43);
		float iris = 1.0-smoothstep(.36,.45,radial);
		vec3 amber = mix(vec3(.23,.13,.055),vec3(.67,.43,.17),smoothstep(.07,.33,-iris_pos.y+.12));
		vec3 color = mix(ivory,amber,iris);
		float pupil = 1.0-smoothstep(.18,.25,radial);
		color = mix(color,vec3(.025,.022,.036),pupil);
		float glint = 1.0-smoothstep(.065,.14,length(iris_pos-vec2(-.09,.12)));
		color = mix(color,vec3(.97,.94,.83),glint*.85);
		ALBEDO = color*(.76+.24*brow);
	}
}
