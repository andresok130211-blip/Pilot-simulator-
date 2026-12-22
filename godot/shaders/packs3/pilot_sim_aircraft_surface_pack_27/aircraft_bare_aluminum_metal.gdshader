shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D metal_albedo : source_color, repeat_enable;
uniform sampler2D metal_normal : hint_normal, repeat_enable;
uniform sampler2D metal_roughness : hint_default_white, repeat_enable;
uniform float metallic_value : hint_range(0.0, 1.0) = 1.0;
uniform float roughness_scale : hint_range(0.0, 1.0) = 1.0;
uniform float uv_scale : hint_range(0.01, 50.0) = 1.0;

void fragment() {
    vec2 uv = UV * uv_scale;
    ALBEDO = texture(metal_albedo, uv).rgb;
    NORMAL_MAP = texture(metal_normal, uv).rgb;
    ROUGHNESS = clamp(texture(metal_roughness, uv).r * roughness_scale, 0.08, 1.0);
    METALLIC = metallic_value;
}
