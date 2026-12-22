shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D asphalt_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D asphalt_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D roughness_map : filter_linear_mipmap, repeat_enable;
uniform float uv_scale : hint_range(0.01, 100.0) = 8.0;
uniform float wetness : hint_range(0.0, 1.0) = 0.18;
uniform float normal_strength : hint_range(0.0, 2.0) = 0.7;
uniform bool use_normal = true;

void fragment() {
    vec2 uv = UV * uv_scale;
    ALBEDO = texture(asphalt_albedo, uv).rgb;
    if (use_normal) {
        NORMAL_MAP = texture(asphalt_normal, uv).rgb;
        NORMAL_MAP_DEPTH = normal_strength;
    }
    float base_r = texture(roughness_map, uv).r;
    ROUGHNESS = mix(base_r, max(0.08, base_r * 0.42), wetness);
    METALLIC = 0.0;
}
