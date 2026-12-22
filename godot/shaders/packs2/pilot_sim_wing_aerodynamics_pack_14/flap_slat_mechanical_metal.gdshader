shader_type spatial;
uniform sampler2D metal_tex : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D normal_tex : hint_normal, repeat_enable, filter_linear_mipmap;
uniform sampler2D roughness_tex : repeat_enable, filter_linear_mipmap;
uniform float brushed_scale = 7.0;
void fragment() {
    vec2 uv = UV * vec2(brushed_scale, 1.0);
    ALBEDO = texture(metal_tex, uv).rgb;
    NORMAL_MAP = texture(normal_tex, uv).rgb;
    ROUGHNESS = texture(roughness_tex, uv).r;
    METALLIC = 0.88;
}