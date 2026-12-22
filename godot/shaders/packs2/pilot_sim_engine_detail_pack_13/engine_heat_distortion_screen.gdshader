shader_type spatial;
render_mode unshaded, fog_disabled;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform sampler2D distortion_noise : repeat_enable, filter_linear_mipmap;
uniform float distortion_strength : hint_range(0.0, 0.05) = 0.012;
uniform float noise_scale = 5.0;
uniform float flow_speed = 0.7;
void fragment() {
    vec2 uv = SCREEN_UV;
    vec2 flow_uv = UV * noise_scale + vec2(0.0, TIME * flow_speed);
    vec2 offset = (texture(distortion_noise, flow_uv).rg * 2.0 - 1.0) * distortion_strength;
    ALBEDO = texture(screen_tex, uv + offset).rgb;
}