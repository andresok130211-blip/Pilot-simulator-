shader_type spatial;
uniform sampler2D concrete_albedo : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D concrete_normal : hint_normal, repeat_enable, filter_linear_mipmap;
uniform sampler2D concrete_roughness : repeat_enable, filter_linear_mipmap;
uniform float facade_tiling = 3.0;
uniform float weathering : hint_range(0.0, 1.0) = 0.25;
uniform vec3 weather_tint : source_color = vec3(0.72, 0.70, 0.66);
void fragment() {
    vec2 uv = UV * facade_tiling;
    vec3 base = texture(concrete_albedo, uv).rgb;
    float dirt = texture(concrete_roughness, uv * 0.6).g;
    ALBEDO = mix(base, base * weather_tint, dirt * weathering);
    NORMAL_MAP = texture(concrete_normal, uv).rgb;
    ROUGHNESS = max(texture(concrete_roughness, uv).r, 0.72);
}