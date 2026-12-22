shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform sampler2D mud_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D mud_roughness : filter_linear_mipmap, repeat_enable;
uniform float uv_scale = 12.0;
uniform float wetness : hint_range(0.0, 1.0) = 0.4;
uniform float puddle_contrast : hint_range(0.0, 2.0) = 0.5;
void fragment() {
    vec2 uv = UV * uv_scale;
    float r = texture(mud_roughness, uv).r;
    float puddle = smoothstep(0.65, 0.9, r) * puddle_contrast;
    ALBEDO = texture(mud_albedo, uv).rgb * (1.0 - wetness * puddle * 0.18);
    ROUGHNESS = mix(r, 0.08, wetness * puddle);
    METALLIC = 0.0;
}