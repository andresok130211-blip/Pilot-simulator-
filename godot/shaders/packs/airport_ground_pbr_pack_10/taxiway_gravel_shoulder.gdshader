shader_type spatial;
uniform sampler2D gravel_albedo : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D gravel_normal : hint_normal, repeat_enable, filter_linear_mipmap;
uniform sampler2D gravel_roughness : repeat_enable, filter_linear_mipmap;
uniform float tiling = 12.0;
uniform float color_variation : hint_range(0.0, 0.4) = 0.12;
void fragment() {
    vec2 uv = UV * tiling;
    vec3 c = texture(gravel_albedo, uv).rgb;
    float r = texture(gravel_roughness, uv).r;
    float variation = texture(gravel_roughness, uv * 0.37).g;
    ALBEDO = c * mix(1.0 - color_variation, 1.0 + color_variation, variation);
    NORMAL_MAP = texture(gravel_normal, uv).rgb;
    ROUGHNESS = max(r, 0.72);
}