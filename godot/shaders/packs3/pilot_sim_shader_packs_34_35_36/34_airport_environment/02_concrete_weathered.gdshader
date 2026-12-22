shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D roughness_tex : filter_linear_mipmap, repeat_enable;
uniform float uv_scale = 6.0;
uniform float normal_strength : hint_range(0.0, 2.0) = 0.8;
uniform float dirt_amount : hint_range(0.0, 1.0) = 0.2;
void fragment() {
    vec2 uv = UV * uv_scale;
    vec3 base = texture(albedo_tex, uv).rgb;
    float dirt = texture(roughness_tex, uv * 0.37).r;
    ALBEDO = mix(base, base * vec3(0.62, 0.59, 0.53), dirt * dirt_amount);
    NORMAL_MAP = texture(normal_tex, uv).rgb;
    NORMAL_MAP_DEPTH = normal_strength;
    ROUGHNESS = 0.92;
    METALLIC = 0.0;
}