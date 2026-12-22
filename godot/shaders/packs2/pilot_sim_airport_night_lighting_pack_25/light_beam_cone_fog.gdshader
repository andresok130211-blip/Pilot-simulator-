shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;

uniform vec4 beam_color : source_color = vec4(1.0, 0.83, 0.62, 1.0);
uniform float beam_energy : hint_range(0.0, 8.0) = 0.7;
uniform float edge_softness : hint_range(0.01, 1.0) = 0.35;
uniform float distance_fade : hint_range(0.1, 10.0) = 2.0;
uniform float noise_strength : hint_range(0.0, 1.0) = 0.12;
uniform float noise_scale : hint_range(0.1, 80.0) = 14.0;

void fragment() {
    float radial = length(UV - vec2(0.5, 0.5)) * 2.0;
    float edge = 1.0 - smoothstep(1.0 - edge_softness, 1.0, radial);
    float longitudinal = pow(max(UV.y, 0.001), distance_fade);
    float noise = 1.0 - noise_strength * (0.5 + 0.5 * sin(UV.x * noise_scale + UV.y * noise_scale * 1.7 + TIME * 0.25));
    float alpha = edge * longitudinal * noise * beam_color.a;
    ALBEDO = beam_color.rgb;
    EMISSION = beam_color.rgb * beam_energy * alpha;
    ALPHA = alpha;
}
