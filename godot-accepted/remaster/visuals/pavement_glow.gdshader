shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never, blend_add;

uniform vec4 tint : source_color = vec4(0.92, 0.59, 0.21, 1.0);
uniform float phase_seconds = 0.0;

void fragment() {
    vec2 xy = UV * 2.0 - 1.0;
    float radius = length(xy);
    float glow = 1.0 - smoothstep(0.05, 0.99, radius);
    float flicker = 0.87 + 0.07 * sin(phase_seconds * 4.6) + 0.06 * sin(phase_seconds * 7.3 + 0.8);
    ALBEDO = tint.rgb;
    ALPHA = glow * glow * flicker * 0.18;
}

