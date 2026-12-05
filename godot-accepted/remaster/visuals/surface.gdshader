shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec4 deep_color : source_color = vec4(0.1, 0.28, 0.35, 1.0);
uniform vec4 sky_color : source_color = vec4(0.46, 0.68, 0.74, 1.0);
uniform vec2 direction = vec2(0.38, 0.92);
uniform float frequency = 2.0;
uniform float speed = 1.0;
uniform float roughness = 0.26;
uniform float strength = 0.52;
uniform float phase_seconds = 0.0;
varying vec3 world_point;

void vertex() {
    world_point = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
    if (CAMERA_POSITION_WORLD.y < world_point.y + 0.015) {
        discard;
    }
    vec2 side = vec2(-direction.y, direction.x);
    float along = dot(world_point.xz, direction);
    float across = dot(world_point.xz, side);
    float long_wave = along * frequency - phase_seconds * speed;
    float short_wave = across * (frequency * 2.4) + along * 0.7 - phase_seconds * speed * 1.62;
    vec2 slope = direction * cos(long_wave) * 0.62 + side * cos(short_wave) * 0.36;
    vec3 normal = normalize(vec3(slope.x * roughness, 1.0, slope.y * roughness));
    vec3 sight = normalize(CAMERA_POSITION_WORLD - world_point);
    float fresnel = pow(1.0 - clamp(dot(normal, sight), 0.0, 1.0), 3.5);
    vec3 light = normalize(vec3(-0.48, 0.83, 0.26));
    float shine = pow(max(dot(normal, normalize(light + sight)), 0.0), 43.0);
    float flow = 0.5 + 0.33 * sin(long_wave) + 0.17 * sin(short_wave);
    vec3 base = deep_color.rgb * mix(0.77, 1.18, flow);
    ALBEDO = mix(base, sky_color.rgb, fresnel * 0.86) + sky_color.rgb * shine * 0.39;
    float edge = min(min(UV.x, 1.0 - UV.x), min(UV.y, 1.0 - UV.y));
    ALPHA = min(1.0, strength + fresnel * 0.20) * smoothstep(0.0, 0.075, edge);
}

