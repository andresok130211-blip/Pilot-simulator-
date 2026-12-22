shader_type spatial;
uniform sampler2D base_tex : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D stain_mask : repeat_enable, filter_linear_mipmap;
uniform sampler2D normal_tex : hint_normal, repeat_enable, filter_linear_mipmap;
uniform vec3 stain_color : source_color = vec3(0.12, 0.105, 0.085);
uniform float stain_strength : hint_range(0.0, 1.0) = 0.5;
uniform float oil_sheen : hint_range(0.0, 1.0) = 0.18;
void fragment() {
    vec3 base = texture(base_tex, UV).rgb;
    float stain = texture(stain_mask, UV * 2.0).r;
    ALBEDO = mix(base, base * stain_color, stain * stain_strength);
    NORMAL_MAP = texture(normal_tex, UV).rgb;
    ROUGHNESS = mix(0.88, 0.24, stain * oil_sheen);
    METALLIC = stain * oil_sheen * 0.12;
}