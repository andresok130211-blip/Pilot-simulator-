shader_type spatial;
render_mode unshaded, blend_add, cull_disabled;
uniform vec4 beam_color : source_color = vec4(0.78, 0.88, 1.0, 0.16);
uniform float intensity : hint_range(0.0, 8.0) = 1.2;
uniform float edge_softness : hint_range(0.01, 1.0) = 0.35;
void fragment() {
    float radial = length(UV - vec2(0.5)) * 2.0;
    float mask = 1.0 - smoothstep(1.0 - edge_softness, 1.0, radial);
    ALBEDO = beam_color.rgb;
    EMISSION = beam_color.rgb * intensity * mask;
    ALPHA = beam_color.a * mask;
}