shader_type spatial;
uniform sampler2D base_tex : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D hot_mask : repeat_enable, filter_linear_mipmap;
uniform vec3 hot_color : source_color = vec3(1.0, 0.24, 0.045);
uniform float glow_strength : hint_range(0.0, 15.0) = 2.5;
void fragment() {
    float mask = texture(hot_mask, UV).r;
    ALBEDO = texture(base_tex, UV).rgb;
    EMISSION = hot_color * mask * glow_strength;
    METALLIC = 0.86;
    ROUGHNESS = 0.34;
}