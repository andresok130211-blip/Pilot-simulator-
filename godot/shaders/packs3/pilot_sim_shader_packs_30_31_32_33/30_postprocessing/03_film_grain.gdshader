shader_type canvas_item;
uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear;
uniform float grain_strength : hint_range(0.0, 0.02) = 0.004;
uniform float time_value = 0.0;

float hash21(vec2 p) {
    p = fract(p * vec2(123.34, 456.21));
    p += dot(p, p + 45.32);
    return fract(p.x * p.y);
}

void fragment() {
    vec3 c = textureLod(screen_texture, SCREEN_UV, 0.0).rgb;
    // Шум привязан к физическим пикселям экрана: без крупных UV-клеток и полос.
    vec2 pixel = floor(FRAGCOORD.xy);
    float frame = floor(time_value * 12.0);
    float n = hash21(pixel + vec2(frame, frame * 0.37)) - 0.5;
    COLOR = vec4(max(c + n * grain_strength, vec3(0.0)), 1.0);
}
