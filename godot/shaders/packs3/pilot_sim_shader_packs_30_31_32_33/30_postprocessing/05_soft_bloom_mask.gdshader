shader_type canvas_item;
uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear;
uniform float threshold : hint_range(0.5, 3.0) = 1.25;
uniform float intensity : hint_range(0.0, 1.0) = 0.12;
uniform float radius_pixels : hint_range(0.0, 4.0) = 1.5;
void fragment() {
    vec2 px = SCREEN_PIXEL_SIZE * radius_pixels;
    vec3 c = texture(screen_texture, SCREEN_UV).rgb;
    vec3 blur = texture(screen_texture, SCREEN_UV + vec2(px.x, 0.0)).rgb;
    blur += texture(screen_texture, SCREEN_UV - vec2(px.x, 0.0)).rgb;
    blur += texture(screen_texture, SCREEN_UV + vec2(0.0, px.y)).rgb;
    blur += texture(screen_texture, SCREEN_UV - vec2(0.0, px.y)).rgb;
    blur *= 0.25;
    float lum = dot(blur, vec3(0.2126, 0.7152, 0.0722));
    float mask = smoothstep(threshold, threshold + 0.6, lum);
    COLOR = vec4(c + blur * mask * intensity, 1.0);
}