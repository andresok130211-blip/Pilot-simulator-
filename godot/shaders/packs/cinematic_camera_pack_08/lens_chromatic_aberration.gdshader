shader_type canvas_item;
uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear;
uniform float amount : hint_range(0.0, 0.02) = 0.0025;
uniform float edge_falloff : hint_range(0.1, 4.0) = 1.6;
void fragment() {
    vec2 centered = SCREEN_UV - 0.5;
    float edge = pow(clamp(length(centered) * 1.4142, 0.0, 1.0), edge_falloff);
    vec2 shift = centered * amount * edge;
    float r = textureLod(screen_texture, clamp(SCREEN_UV + shift, vec2(0.001), vec2(0.999)), 0.0).r;
    float g = textureLod(screen_texture, SCREEN_UV, 0.0).g;
    float b = textureLod(screen_texture, clamp(SCREEN_UV - shift, vec2(0.001), vec2(0.999)), 0.0).b;
    COLOR = vec4(r, g, b, 1.0);
}