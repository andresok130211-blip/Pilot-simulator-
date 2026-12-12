shader_type canvas_item;
uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear;
uniform sampler2D distortion_noise : filter_linear, repeat_enable;
uniform float distortion : hint_range(0.0, 0.025) = 0.004;
uniform float noise_scale = 9.0;
uniform float flow_speed = 0.7;
void fragment() {
    vec2 uv = SCREEN_UV * noise_scale + vec2(0.0, TIME * flow_speed);
    vec2 n = texture(distortion_noise, uv).rg * 2.0 - 1.0;
    vec2 sample_uv = clamp(SCREEN_UV + n * distortion, vec2(0.001), vec2(0.999));
    COLOR = texture(screen_texture, sample_uv);
}