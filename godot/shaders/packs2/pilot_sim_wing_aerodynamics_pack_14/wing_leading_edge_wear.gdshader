shader_type spatial;
uniform sampler2D base_tex : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D normal_tex : hint_normal, repeat_enable, filter_linear_mipmap;
uniform sampler2D wear_mask : repeat_enable, filter_linear_mipmap;
uniform vec3 worn_tint : source_color = vec3(0.58, 0.59, 0.58);
uniform float wear_strength : hint_range(0.0, 1.0) = 0.3;
void fragment() {
    float wear = texture(wear_mask, UV).r * wear_strength;
    ALBEDO = mix(texture(base_tex, UV).rgb, worn_tint, wear);
    NORMAL_MAP = texture(normal_tex, UV).rgb;
    ROUGHNESS = mix(0.42, 0.72, wear);
    METALLIC = 0.35;
}