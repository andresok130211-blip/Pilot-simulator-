shader_type spatial;
uniform sampler2D base_tex : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D frost_mask : repeat_enable, filter_linear_mipmap;
uniform sampler2D frost_normal : hint_normal, repeat_enable, filter_linear_mipmap;
uniform vec3 ice_color : source_color = vec3(0.72, 0.84, 0.91);
uniform float frost_amount : hint_range(0.0, 1.0) = 0.0;
void fragment() {
    float frost = texture(frost_mask, UV).r * frost_amount;
    ALBEDO = mix(texture(base_tex, UV).rgb, ice_color, frost);
    NORMAL_MAP = texture(frost_normal, UV).rgb;
    ROUGHNESS = mix(0.42, 0.28, frost);
    METALLIC = 0.04 * frost;
}