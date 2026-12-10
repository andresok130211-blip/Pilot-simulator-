shader_type canvas_item;
uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear;
uniform float strength : hint_range(0.0, 1.0) = 0.28;
uniform float roundness : hint_range(0.5, 2.0) = 1.15;
uniform float softness : hint_range(0.1, 2.0) = 0.65;
void fragment() {
    vec4 src = textureLod(screen_texture, SCREEN_UV, 0.0);
    vec2 p = (SCREEN_UV - 0.5) * vec2(1.0, 1.0 / SCREEN_PIXEL_SIZE.y * SCREEN_PIXEL_SIZE.x);
    float d = length(p * vec2(1.0, roundness));
    float v = smoothstep(0.35, 0.35 + softness, d);
    src.rgb *= 1.0 - v * strength;
    COLOR = src;
}