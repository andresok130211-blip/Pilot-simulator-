shader_type spatial;
render_mode unshaded, blend_add, depth_draw_opaque, cull_disabled;

uniform vec3 beam_color : source_color = vec3(1.0, 0.88, 0.68);
uniform float intensity : hint_range(0.0, 12.0) = 1.4;
uniform float beam_length : hint_range(0.1, 1.0) = 0.9;
uniform float beam_spread : hint_range(0.05, 1.0) = 0.45;
uniform float edge_softness : hint_range(0.01, 0.5) = 0.18;

void fragment() {
    float forward = clamp(UV.y, 0.0, 1.0);
    float width_at_depth = mix(0.035, beam_spread, forward);
    float lateral = abs(UV.x - 0.5);
    float cone = 1.0 - smoothstep(width_at_depth - edge_softness, width_at_depth, lateral);
    float fade = (1.0 - smoothstep(beam_length * 0.7, beam_length, forward)) * (1.0 - forward * 0.45);
    float beam = cone * fade;
    vec3 c = beam_color * intensity * beam;
    ALBEDO = c;
    EMISSION = c;
    ALPHA = beam * 0.18;
}
