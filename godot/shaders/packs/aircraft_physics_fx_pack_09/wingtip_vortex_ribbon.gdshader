shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded;
uniform sampler2D noise_texture : repeat_enable, filter_linear;
uniform vec4 vortex_color : source_color = vec4(0.86, 0.93, 1.0, 0.38);
uniform float opacity : hint_range(0.0, 1.0) = 0.5;
uniform float twist = 7.0;
uniform float noise_scale = 2.5;
uniform float scroll_speed = 0.35;
void fragment() {
    vec2 uv = UV;
    float n = texture(noise_texture, vec2(uv.x * noise_scale, uv.y + TIME * scroll_speed)).r;
    float center = 0.5 + sin(uv.x * twist + TIME * 0.4) * 0.08;
    float width_mask = 1.0 - smoothstep(0.02, 0.48, abs(uv.y - center));
    float fade = smoothstep(0.0, 0.16, uv.x) * (1.0 - smoothstep(0.72, 1.0, uv.x));
    ALBEDO = vortex_color.rgb;
    ALPHA = width_mask * fade * mix(0.55, 1.0, n) * opacity * vortex_color.a;
}