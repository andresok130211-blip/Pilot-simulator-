shader_type spatial;
uniform sampler2D concrete_albedo : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D concrete_normal : hint_normal, repeat_enable, filter_linear_mipmap;
uniform sampler2D crack_mask : repeat_enable, filter_linear_mipmap;
uniform float crack_strength : hint_range(0.0, 1.0) = 0.55;
uniform float crack_scale = 3.0;
uniform vec3 crack_tint : source_color = vec3(0.24, 0.23, 0.21);
void fragment() {
    vec2 uv = UV * crack_scale;
    vec3 base = texture(concrete_albedo, uv).rgb;
    float cracks = texture(crack_mask, uv).r;
    ALBEDO = mix(base, crack_tint, (1.0 - cracks) * crack_strength);
    NORMAL_MAP = texture(concrete_normal, uv).rgb;
    ROUGHNESS = 0.9;
}