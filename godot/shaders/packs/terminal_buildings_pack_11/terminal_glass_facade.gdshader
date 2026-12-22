shader_type spatial;
render_mode cull_back;
uniform sampler2D facade_tint : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D glass_normal : hint_normal, repeat_enable, filter_linear_mipmap;
uniform vec3 glass_color : source_color = vec3(0.55, 0.72, 0.82);
uniform float tint_strength : hint_range(0.0, 1.0) = 0.35;
uniform float roughness_value : hint_range(0.0, 1.0) = 0.12;
uniform float metallic_value : hint_range(0.0, 1.0) = 0.18;
void fragment() {
    vec4 tint = texture(facade_tint, UV);
    ALBEDO = mix(glass_color, tint.rgb, tint_strength);
    NORMAL_MAP = texture(glass_normal, UV).rgb;
    ROUGHNESS = roughness_value;
    METALLIC = metallic_value;
}