shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded;
uniform sampler2D turbulence_noise : repeat_enable, filter_linear;
uniform vec4 contrail_color : source_color = vec4(0.88, 0.93, 1.0, 0.3);
uniform float opacity : hint_range(0.0, 1.0) = 0.42;
uniform float turbulence = 0.22;
uniform float scroll_speed = 0.12;
void fragment() {
    vec2 uv = UV;
    float n = texture(turbulence_noise, uv * 3.0 + vec2(TIME * scroll_speed, 0.0)).r;
    float width = 1.0 - smoothstep(0.08, 0.5, abs(uv.y - 0.5 + (n - 0.5) * turbulence));
    float fade = (1.0 - smoothstep(0.0, 0.15, uv.x)) * smoothstep(0.18, 0.85, uv.x);
    float breakup = smoothstep(0.18, 0.72, n);
    ALBEDO = contrail_color.rgb;
    ALPHA = width * fade * breakup * contrail_color.a * opacity;
}