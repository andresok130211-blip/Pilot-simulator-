shader_type spatial;
uniform sampler2D albedo_tex : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D normal_tex : hint_normal, repeat_enable, filter_linear_mipmap;
uniform sampler2D roughness_tex : repeat_enable, filter_linear_mipmap;
uniform float uv_scale = 1.0;
void fragment() {
    vec2 uv = UV * uv_scale;
    ALBEDO = texture(albedo_tex, uv).rgb;
    NORMAL_MAP = texture(normal_tex, uv).rgb;
    ROUGHNESS = max(texture(roughness_tex, uv).r, 0.7);
    METALLIC = 0.1;
}