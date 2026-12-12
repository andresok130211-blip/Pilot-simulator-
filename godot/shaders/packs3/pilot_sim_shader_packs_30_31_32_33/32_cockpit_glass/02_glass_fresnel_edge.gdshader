shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_opaque;
uniform vec4 edge_color : source_color = vec4(0.48, 0.72, 0.84, 0.28);
uniform float fresnel_power : hint_range(0.5, 8.0) = 3.2;
uniform float edge_strength : hint_range(0.0, 1.0) = 0.45;
void fragment() {
    float f = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), fresnel_power);
    ALBEDO = edge_color.rgb;
    ROUGHNESS = 0.12;
    ALPHA = edge_color.a * f * edge_strength;
}