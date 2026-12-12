shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;
uniform sampler2D vapor_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform vec4 vapor_tint : source_color = vec4(0.82, 0.9, 1.0, 0.24);
uniform float uv_scale = 3.0;
uniform float flow = 0.12;
uniform float intensity : hint_range(0.0, 6.0) = 1.0;
void fragment() {
    vec2 uv = UV * uv_scale + vec2(TIME * flow, 0.0);
    float n = texture(vapor_tex, uv).r;
    float mask = smoothstep(0.42, 0.72, n);
    ALBEDO = vapor_tint.rgb;
    EMISSION = vapor_tint.rgb * intensity * mask;
    ALPHA = vapor_tint.a * mask;
}