shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled;
uniform vec3 glass_tint : source_color = vec3(0.68, 0.82, 0.91);
uniform float opacity : hint_range(0.0, 1.0) = 0.84;
void fragment() {
    ALBEDO = glass_tint;
    ALPHA = opacity;
    ROUGHNESS = 0.08;
    METALLIC = 0.18;
}