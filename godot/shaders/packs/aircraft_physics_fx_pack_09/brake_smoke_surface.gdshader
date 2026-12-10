shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded;
uniform sampler2D smoke_noise : repeat_enable, filter_linear;
uniform vec4 smoke_color : source_color = vec4(0.24, 0.25, 0.27, 0.34);
uniform float opacity : hint_range(0.0, 1.0) = 0.55;
uniform float expansion = 1.8;
uniform float rise_speed = 0.25;
void fragment() {
    vec2 uv = (UV - 0.5) / max(0.2, 1.0 + TIME * 0.015 * expansion) + 0.5;
    uv.y -= TIME * rise_speed * 0.05;
    float n = texture(smoke_noise, uv * 2.4 + vec2(0.0, TIME * 0.12)).r;
    float radial = 1.0 - smoothstep(0.18, 0.52, length((UV - 0.5) * vec2(1.0, 1.6)));
    float alpha = radial * smoothstep(0.24, 0.68, n) * smoke_color.a * opacity;
    ALBEDO = smoke_color.rgb;
    ALPHA = alpha;
}