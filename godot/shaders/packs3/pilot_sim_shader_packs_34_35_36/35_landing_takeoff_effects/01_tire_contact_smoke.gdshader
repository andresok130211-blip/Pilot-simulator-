shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;
uniform sampler2D smoke_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform vec4 smoke_tint : source_color = vec4(0.48, 0.5, 0.52, 0.7);
uniform float opacity : hint_range(0.0, 1.0) = 0.65;
uniform float fade_power : hint_range(0.2, 5.0) = 1.4;
void fragment() {
    vec4 s = texture(smoke_tex, UV) * smoke_tint;
    float fade = pow(clamp(1.0 - UV.y, 0.0, 1.0), fade_power);
    ALBEDO = s.rgb;
    ALPHA = s.a * fade * opacity;
}