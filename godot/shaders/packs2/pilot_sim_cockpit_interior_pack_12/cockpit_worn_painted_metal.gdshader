shader_type spatial;
uniform sampler2D paint_tex : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D normal_tex : hint_normal, repeat_enable, filter_linear_mipmap;
uniform sampler2D wear_mask : repeat_enable, filter_linear_mipmap;
uniform vec3 paint_color : source_color = vec3(0.16, 0.19, 0.18);
uniform vec3 bare_metal : source_color = vec3(0.42, 0.44, 0.43);
uniform float wear_amount : hint_range(0.0, 1.0) = 0.28;
void fragment() {
    float wear = texture(wear_mask, UV).r * wear_amount;
    ALBEDO = mix(texture(paint_tex, UV).rgb * paint_color, bare_metal, wear);
    NORMAL_MAP = texture(normal_tex, UV).rgb;
    METALLIC = mix(0.12, 0.82, wear);
    ROUGHNESS = mix(0.7, 0.34, wear);
}