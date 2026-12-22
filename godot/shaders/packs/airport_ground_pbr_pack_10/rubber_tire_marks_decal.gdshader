shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled;
uniform sampler2D tire_mark_tex : source_color, repeat_disable, filter_linear_mipmap;
uniform vec3 mark_color : source_color = vec3(0.055, 0.052, 0.05);
uniform float opacity : hint_range(0.0, 1.0) = 0.8;
uniform float roughness_value : hint_range(0.0, 1.0) = 0.94;
void fragment() {
    vec4 mark = texture(tire_mark_tex, UV);
    ALBEDO = mark_color * mark.rgb;
    ALPHA = mark.a * opacity;
    ROUGHNESS = roughness_value;
}