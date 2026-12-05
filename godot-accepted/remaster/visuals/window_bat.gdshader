shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
uniform float phase = 0.0;
uniform float opacity = 1.0;

void vertex() {
	if (UV.x > 0.5) {
		float span = abs(VERTEX.x);
		float arm = max(0.0,span-.018);
		float shoulder = .72*sin(phase) + .17*sin(phase*2.0+.2);
		float outer = max(0.0,span-.100);
		float tip = 1.07*sin(phase-.62);
		VERTEX.y += (arm-outer)*sin(shoulder) + outer*sin(tip);
		VERTEX.x = sign(VERTEX.x)*(.018+(arm-outer)*cos(shoulder)+outer*cos(tip));
	}
}

void fragment() {
	// Ordered fade preserves solid silhouettes and depth writes until the last wingbeat.
	float rank = fract(52.9829189*fract(dot(floor(FRAGCOORD.xy),vec2(.06711056,.00583715))));
	if (rank > opacity) { discard; }
	ALBEDO = COLOR.rgb;
}