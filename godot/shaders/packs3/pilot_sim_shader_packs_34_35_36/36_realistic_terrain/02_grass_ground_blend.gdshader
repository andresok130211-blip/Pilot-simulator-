shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform sampler2D grass_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D soil_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D blend_mask : filter_linear_mipmap, repeat_enable;
uniform float uv_scale = 18.0;
uniform float mask_contrast : hint_range(0.2, 4.0) = 1.0;
void fragment() {
    vec2 uv = UV * uv_scale;
    float m = clamp((texture(blend_mask, UV).r - 0.5) * mask_contrast + 0.5, 0.0, 1.0);
    ALBEDO = mix(texture(soil_tex, uv).rgb, texture(grass_tex, uv).rgb, m);
    ROUGHNESS = 0.95;
    METALLIC = 0.0;
}