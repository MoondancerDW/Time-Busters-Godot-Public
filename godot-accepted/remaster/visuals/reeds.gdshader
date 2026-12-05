shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;

uniform float phase_seconds = 0.0;
uniform vec4 shady : source_color = vec4(0.12, 0.29, 0.09, 1.0);
uniform vec4 bright : source_color = vec4(0.43, 0.60, 0.19, 1.0);
varying float seed;

void vertex() {
    seed = INSTANCE_CUSTOM.r;
    float height = clamp(UV.y, 0.0, 1.0);
    vec3 origin = MODEL_MATRIX[3].xyz;
    float gust = sin(dot(origin.xz, vec2(0.89, 0.54)) - phase_seconds * 1.9 + seed * 1.6);
    VERTEX.xz += vec2(0.19, 0.11) * height * height * (0.31 + gust * 0.48);
}

void fragment() {
    float ridge = 1.0 - abs(UV.x * 2.0 - 1.0);
    ALBEDO = mix(shady.rgb, bright.rgb, smoothstep(0.07, 0.95, UV.y) * (0.45 + seed * 0.3 + ridge * 0.25));
}

