shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, shadows_disabled, fog_disabled;

uniform sampler2D scene_color : hint_screen_texture, filter_linear, repeat_disable;
uniform vec4 edge_color : source_color;
uniform float phase_seconds;
uniform float local_phase;
varying float plane_distance;
varying float eye_distance;

void vertex() {
	vec3 offset = CAMERA_POSITION_WORLD - MODEL_MATRIX[3].xyz;
	plane_distance = abs(dot(offset, normalize(MODEL_MATRIX[2].xyz)));
	eye_distance = length(offset);
}

float ridge(float x, float width) {
	float d = x / width;
	return exp(-d*d);
}

void fragment() {
	vec2 p = UV*2.0-1.0;
	float t = phase_seconds*.8 + local_phase;
	float theta = atan(p.y,p.x);
	float r = length(p);
	// Small contour variations turn at different rates. Nothing is sampled
	// or tinted outside the oval, including the four corners of the quad.
	float wave = .027*sin(3.0*theta-t) + .018*sin(5.0*theta+1.3*t);
	float radius = r-wave;
	float envelope = 1.0-smoothstep(.86,.985,radius);
	float near_fade = smoothstep(.16,.85,plane_distance);
	float far_fade = 1.0-smoothstep(9.0,17.0,eye_distance);
	float visibility = envelope*near_fade*far_fade;
	if (visibility < .009) { discard; }
	vec2 direction = p/max(r,.08);
	float crest_radius = .51 + .29*sin(.8*t+.55*sin(theta*2.0-t));
	float band = ridge(radius-crest_radius,.12);
	float curl = sin(6.8*p.y-2.1*t) + .54*sin(9.0*p.x+4.0*p.y+t);
	vec2 shift = (direction*band*.95 + vec2(curl, .68*sin(6.5*p.x+1.6*t))) * .009;
	// Scale horizontal sampling for each viewport's own aspect ratio.
	shift.x *= VIEWPORT_SIZE.y/VIEWPORT_SIZE.x;
	shift *= near_fade * min(1.0, 2.7/max(eye_distance,.5));
	vec2 sample_uv = clamp(SCREEN_UV+shift,vec2(.001),vec2(.999));
	vec3 refracted = texture(scene_color, sample_uv).rgb;
	float crest = .83 + .035*sin(2.0*theta+t);
	float arc = ridge(radius-crest,.024) * smoothstep(-.05,.55,sin(2.0*theta-.90*t+.5*sin(theta+t)));
	float thread = ridge(radius-crest+.055,.013) * smoothstep(.20,.86,sin(3.0*theta+.75*t));
	float shine = .72*arc+.40*thread;
	ALBEDO = mix(refracted,edge_color.rgb,clamp(shine,0.0,.83));
	ALPHA = visibility * (.52 + .25*band + .21*shine);
}