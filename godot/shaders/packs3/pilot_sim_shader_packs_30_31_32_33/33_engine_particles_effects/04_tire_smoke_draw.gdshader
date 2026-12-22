shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never;
uniform sampler2D smoke_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform vec4 smoke_tint : source_color = vec4(0.48, 0.49, 0.5, 0.65);
uniform float opacity : hint_range(0.0, 1.0) = 0.65;
uniform float soft_edge : hint_range(0.0, 1.0) = 0.35;
void fragment() {
    vec4 s = texture(smoke_texture, UV) * smoke_tint;
    float edge = 1.0 - smoothstep(1.0 - soft_edge, 1.0, length((UV - 0.5) * 2.0));
    ALBEDO = s.rgb;
    ALPHA = s.a * edge * opacity;
}