shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;

uniform float phase_seconds = 0.0;
uniform bool snowfall = true;
uniform float fall_distance = 2.0;
uniform vec4 tint : source_color = vec4(0.8, 0.92, 1.0, 1.0);
varying float opacity;

void vertex() {
    float seed = INSTANCE_CUSTOM.r;
    float size = INSTANCE_CUSTOM.g;
    float velocity = snowfall ? mix(0.18, 0.39, INSTANCE_CUSTOM.b) : mix(1.65, 2.38, INSTANCE_CUSTOM.b);
    vec3 emitter = MODEL_MATRIX[3].xyz;
    vec3 centre = emitter;
    float cycle = fract(seed - phase_seconds * velocity);
    centre.y += cycle * fall_distance;
    float drift = sin(phase_seconds * 1.1 + seed * 31.0) * (snowfall ? 0.12 : 0.018);
    centre.x += drift;
    centre.z += drift * 0.47;
    vec3 camera_right = normalize(INV_VIEW_MATRIX[0].xyz);
    float width = snowfall ? mix(0.009, 0.018, size) : mix(0.003, 0.006, size);
    float height = snowfall ? width : width * 14.0;
    vec3 axis = snowfall ? normalize(INV_VIEW_MATRIX[1].xyz) : normalize(vec3(0.11, 1.0, 0.03));
    vec3 world_point = centre + camera_right * VERTEX.x * width + axis * VERTEX.y * height;
    // Instances use translation-only transforms.
    VERTEX = world_point - emitter;
    float distance_to_eye = length(CAMERA_POSITION_WORLD - centre);
    opacity = smoothstep(0.19, 0.48, distance_to_eye) * (1.0 - smoothstep(9.0, 19.0, distance_to_eye));
    opacity *= smoothstep(0.0, 0.10, cycle) * (1.0 - smoothstep(0.85, 1.0, cycle));
}

void fragment() {
    vec2 coords = abs(UV * 2.0 - 1.0);
    float brush = snowfall ? 1.0 - smoothstep(0.28, 0.95, length(coords)) : (1.0 - coords.x) * (1.0 - coords.y);
    ALBEDO = tint.rgb;
    ALPHA = opacity * brush * (snowfall ? 0.62 : 0.42);
}

