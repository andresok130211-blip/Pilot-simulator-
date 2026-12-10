shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded;
uniform sampler2D plume_noise : repeat_enable, filter_linear;
uniform vec4 exhaust_color : source_color = vec4(1.0, 0.42, 0.12, 0.7);
uniform float intensity : hint_range(0.0, 8.0) = 2.0;
uniform float flicker_speed = 7.0;
uniform float plume_length = 1.0;
void fragment() {
    vec2 uv = UV;
    float n = texture(plume_noise, vec2(uv.x * 2.0, uv.y * 3.0 - TIME * 0.8)).r;
    float core = 1.0 - smoothstep(0.02, 0.5, abs(uv.x - 0.5) * (1.0 + uv.y * 2.0));
    float tail = 1.0 - smoothstep(0.25, 1.0, uv.y / max(plume_length, 0.01));
    float flicker = 0.82 + 0.18 * sin(TIME * flicker_speed + n * 8.0);
    ALBEDO = exhaust_color.rgb;
    EMISSION = exhaust_color.rgb * intensity * core * tail * flicker * n;
    ALPHA = core * tail * exhaust_color.a * n;
}