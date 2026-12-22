shader_type spatial;
uniform sampler2D albedo_tex : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D normal_tex : hint_normal, repeat_enable, filter_linear_mipmap;
uniform sampler2D roughness_tex : repeat_enable, filter_linear_mipmap;
uniform float uv_scale = 3.0;
uniform vec3 paint_tint : source_color = vec3(0.82, 0.84, 0.86);
void fragment() {
    vec2 uv = UV * uv_scale;
    ALBEDO = texture(albedo_tex, uv).rgb * paint_tint;
    NORMAL_MAP = texture(normal_tex, uv).rgb;
    ROUGHNESS = texture(roughness_tex, uv).r;
    METALLIC = 0.22;
}