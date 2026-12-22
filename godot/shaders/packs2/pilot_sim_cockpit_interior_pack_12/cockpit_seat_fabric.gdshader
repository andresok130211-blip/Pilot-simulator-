shader_type spatial;
uniform sampler2D fabric_albedo : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D fabric_normal : hint_normal, repeat_enable, filter_linear_mipmap;
uniform sampler2D fabric_roughness : repeat_enable, filter_linear_mipmap;
uniform float weave_scale = 5.0;
uniform vec3 fabric_tint : source_color = vec3(0.18, 0.19, 0.18);
void fragment() {
    vec2 uv = UV * weave_scale;
    ALBEDO = texture(fabric_albedo, uv).rgb * fabric_tint;
    NORMAL_MAP = texture(fabric_normal, uv).rgb;
    ROUGHNESS = max(texture(fabric_roughness, uv).r, 0.58);
    METALLIC = 0.0;
}