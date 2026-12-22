shader_type spatial;
render_mode blend_mix, depth_draw_opaque;
uniform sampler2D marking_tex : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D marking_normal : hint_normal, repeat_enable, filter_linear_mipmap;
uniform vec4 paint_color : source_color = vec4(0.92, 0.91, 0.82, 1.0);
uniform float paint_wear : hint_range(0.0, 1.0) = 0.18;
uniform float roughness_value : hint_range(0.0, 1.0) = 0.78;
void fragment() {
    vec4 tex = texture(marking_tex, UV);
    ALBEDO = mix(paint_color.rgb, tex.rgb * paint_color.rgb, 0.55);
    ALPHA = tex.a * paint_color.a * (1.0 - paint_wear * (1.0 - tex.r));
    NORMAL_MAP = texture(marking_normal, UV).rgb;
    ROUGHNESS = roughness_value;
}