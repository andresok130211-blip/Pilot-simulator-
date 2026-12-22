shader_type canvas_item;
uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear;
uniform sampler2D heat_mask : repeat_disable, filter_linear;
uniform float distortion_strength : hint_range(0.0, 0.03) = 0.006;
uniform float shimmer_speed = 2.0;
uniform float shimmer_scale = 55.0;
void fragment() {
    float mask = texture(heat_mask, SCREEN_UV).r;
    float wave = sin(SCREEN_UV.y * shimmer_scale + TIME * shimmer_speed)
               * cos(SCREEN_UV.x * shimmer_scale * 0.63 - TIME * shimmer_speed * 0.7);
    vec2 offset = vec2(wave, cos(SCREEN_UV.y * shimmer_scale * 0.7 + TIME)) * distortion_strength * mask;
    vec2 uv = clamp(SCREEN_UV + offset, vec2(0.001), vec2(0.999));
    COLOR = textureLod(screen_texture, uv, 0.0);
}