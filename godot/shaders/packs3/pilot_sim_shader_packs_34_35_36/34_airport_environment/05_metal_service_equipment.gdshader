shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform sampler2D metal_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D metal_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform float roughness : hint_range(0.0, 1.0) = 0.38;
uniform float metallic : hint_range(0.0, 1.0) = 0.72;
uniform float uv_scale = 2.0;
void fragment() {
    vec2 uv = UV * uv_scale;
    ALBEDO = texture(metal_albedo, uv).rgb;
    NORMAL_MAP = texture(metal_normal, uv).rgb;
    ROUGHNESS = roughness;
    METALLIC = metallic;
}