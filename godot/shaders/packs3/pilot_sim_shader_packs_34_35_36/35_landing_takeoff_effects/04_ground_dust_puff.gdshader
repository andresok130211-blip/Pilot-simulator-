shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;
uniform sampler2D dust_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform vec4 dust_tint : source_color = vec4(0.58, 0.52, 0.42, 0.48);
uniform float opacity : hint_range(0.0, 1.0) = 0.5;
void fragment() {
    vec4 d = texture(dust_tex, UV) * dust_tint;
    float radial = 1.0 - smoothstep(0.2, 0.72, length((UV - 0.5) * 2.0));
    ALBEDO = d.rgb;
    ALPHA = d.a * radial * opacity;
}