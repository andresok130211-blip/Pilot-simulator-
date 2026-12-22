shader_type spatial;
uniform sampler2D albedo_tex : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D normal_tex : hint_normal, repeat_enable, filter_linear_mipmap;
uniform sampler2D roughness_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D detail_noise : repeat_enable, filter_linear_mipmap;
uniform vec2 uv_scale = vec2(8.0, 8.0);
uniform float roughness_base : hint_range(0.0, 1.0) = 0.82;
uniform float micro_detail : hint_range(0.0, 1.0) = 0.22;
uniform float wetness : hint_range(0.0, 1.0) = 0.0;
uniform float wet_roughness : hint_range(0.02, 1.0) = 0.16;
void fragment() {
    vec2 uv = UV * uv_scale;
    vec4 albedo = texture(albedo_tex, uv);
    float rough = texture(roughness_tex, uv).r;
    float noise = texture(detail_noise, uv * 5.0).r;
    ALBEDO = albedo.rgb * mix(0.92, 1.08, noise * micro_detail);
    NORMAL_MAP = texture(normal_tex, uv).rgb;
    ROUGHNESS = mix(max(roughness_base, rough), wet_roughness, wetness);
    METALLIC = 0.0;
}