shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D ground_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D ground_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D ground_roughness : filter_linear_mipmap, repeat_enable;
uniform float uv_scale : hint_range(0.01, 100.0) = 12.0;
uniform float roughness_fallback : hint_range(0.0, 1.0) = 0.9;
uniform float normal_strength : hint_range(0.0, 2.0) = 1.0;
uniform bool use_normal = true;
uniform bool use_roughness_map = false;

void fragment() {
    vec2 tiled_uv = UV * uv_scale;
    ALBEDO = texture(ground_albedo, tiled_uv).rgb;
    if (use_normal) {
        NORMAL_MAP = texture(ground_normal, tiled_uv).rgb;
        NORMAL_MAP_DEPTH = normal_strength;
    }
    ROUGHNESS = use_roughness_map ? texture(ground_roughness, tiled_uv).r : roughness_fallback;
    METALLIC = 0.0;
}
