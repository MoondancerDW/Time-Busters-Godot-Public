shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_disabled;

uniform float phase_seconds = 0.0;
varying float tint;

void vertex() {
    tint = INSTANCE_CUSTOM.r;
    vec3 origin = MODEL_MATRIX[3].xyz;
    float stem_position = UV.y * UV.y;
    float pulse = sin(phase_seconds * 2.04 + dot(origin.xz, vec2(0.68, 0.44)) + tint);
    VERTEX.x += stem_position * (0.18 * pulse + 0.13);
    VERTEX.z += stem_position * 0.15 * sin(phase_seconds * 1.97 + tint * 3.1);
}

void fragment() {
    float stem = 1.0 - smoothstep(0.013, 0.025, abs(UV.x - 0.5));
    float index = floor(UV.y * 10.0);
    vec2 palm = vec2(abs(UV.x - 0.5), fract(UV.y * 10.0));
    float crown = mix(1.0, 0.19, UV.y);
    float side = UV.x > 0.5 ? 1.0 : -1.0;
    vec2 from_vein = vec2((palm.x - crown * 0.19) * 2.7 / crown, palm.y - 0.48 - side * 0.097);
    from_vein.y -= from_vein.x * (0.37 + mod(index, 3.0) * 0.08) * side;
    float leaf = 1.0 - smoothstep(0.25, 0.43, length(from_vein));
    ALPHA = max(stem, leaf);
    ALPHA_SCISSOR_THRESHOLD = 0.42;
    vec3 base = mix(vec3(0.14, 0.24, 0.056), vec3(0.39, 0.44, 0.13), 0.22 + tint * 0.39 + stem * 0.20);
    ALBEDO = base;
    EMISSION = base * 0.56;
    ROUGHNESS = 0.95;
}

