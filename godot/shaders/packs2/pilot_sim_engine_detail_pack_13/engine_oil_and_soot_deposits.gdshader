shader_type spatial;
uniform sampler2D base_tex : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D normal_tex : hint_normal, repeat_enable, filter_linear_mipmap;
uniform sampler2D deposit_mask : repeat_enable, filter_linear_mipmap;
uniform vec3 deposit_color : source_color = vec3(0.075, 0.068, 0.06);
uniform float deposit_strength : hint_range(0.0, 1.0) = 0.5;
void fragment() {
    float m = texture(deposit_mask, UV).r * deposit_strength;
    ALBEDO = mix(texture(base_tex, UV).rgb, deposit_color, m);
    NORMAL_MAP = texture(normal_tex, UV).rgb;
    ROUGHNESS = mix(0.3, 0.82, m);
    METALLIC = 0.72 * (1.0 - m);
}