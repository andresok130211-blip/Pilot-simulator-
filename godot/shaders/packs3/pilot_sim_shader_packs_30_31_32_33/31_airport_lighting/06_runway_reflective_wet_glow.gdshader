shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D roughness_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D emissive_markings : source_color, filter_linear_mipmap, repeat_enable;
uniform float uv_scale = 8.0;
uniform float wetness : hint_range(0.0, 1.0) = 0.35;
uniform float marking_glow : hint_range(0.0, 8.0) = 0.7;
void fragment() {
    vec2 uv = UV * uv_scale;
    vec3 base = texture(albedo_tex, uv).rgb;
    vec3 marks = texture(emissive_markings, uv).rgb;
    ALBEDO = base;
    ROUGHNESS = mix(texture(roughness_tex, uv).r, 0.12, wetness);
    METALLIC = 0.0;
    EMISSION = marks * marking_glow;
}