shader_type canvas_item;
uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear;
uniform float strength : hint_range(0.0, 0.008) = 0.00035;
uniform float edge_falloff : hint_range(0.0, 2.0) = 1.0;
void fragment() {
    vec2 centered = SCREEN_UV - 0.5;
    vec2 offset = centered * length(centered) * strength * edge_falloff;
    float r = texture(screen_texture, SCREEN_UV + offset).r;
    float g = texture(screen_texture, SCREEN_UV).g;
    float b = texture(screen_texture, SCREEN_UV - offset).b;
    COLOR = vec4(r, g, b, 1.0);
}