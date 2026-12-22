shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform sampler2D facade_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D facade_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform vec4 tint : source_color = vec4(0.82, 0.9, 0.96, 1.0);
uniform float roughness : hint_range(0.0, 1.0) = 0.16;
uniform float metallic : hint_range(0.0, 1.0) = 0.12;
uniform float uv_scale = 1.0;
uniform bool use_normal = false;
void fragment() {
    vec2 uv = UV * uv_scale;
    ALBEDO = texture(facade_texture, uv).rgb * tint.rgb;
    if (use_normal) { NORMAL_MAP = texture(facade_normal, uv).rgb; }
    ROUGHNESS = roughness;
    METALLIC = metallic;
}