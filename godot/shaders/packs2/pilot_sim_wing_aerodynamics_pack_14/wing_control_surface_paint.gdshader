shader_type spatial;
uniform sampler2D paint_tex : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D normal_tex : hint_normal, repeat_enable, filter_linear_mipmap;
uniform sampler2D panel_gap_mask : repeat_enable, filter_linear_mipmap;
uniform vec3 paint_color : source_color = vec3(0.82, 0.84, 0.86);
uniform vec3 gap_color : source_color = vec3(0.075, 0.08, 0.085);
uniform float gap_strength : hint_range(0.0, 1.0) = 0.65;
void fragment() {
    float gap = texture(panel_gap_mask, UV).r * gap_strength;
    vec3 paint = texture(paint_tex, UV).rgb * paint_color;
    ALBEDO = mix(paint, gap_color, gap);
    NORMAL_MAP = texture(normal_tex, UV).rgb;
    ROUGHNESS = 0.52;
    METALLIC = 0.18;
}