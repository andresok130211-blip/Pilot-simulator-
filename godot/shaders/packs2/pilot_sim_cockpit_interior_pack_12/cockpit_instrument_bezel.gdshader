shader_type spatial;
uniform sampler2D albedo_tex : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D normal_tex : hint_normal, repeat_enable, filter_linear_mipmap;
uniform vec3 tint : source_color = vec3(0.12, 0.13, 0.14);
void fragment() {
    ALBEDO = texture(albedo_tex, UV).rgb * tint;
    NORMAL_MAP = texture(normal_tex, UV).rgb;
    METALLIC = 0.68;
    ROUGHNESS = 0.38;
}