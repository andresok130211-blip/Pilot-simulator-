shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;
uniform sampler2D spray_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform vec4 spray_tint : source_color = vec4(0.72, 0.84, 0.96, 0.5);
uniform float brightness : hint_range(0.0, 8.0) = 1.25;
uniform float flow_speed = 0.5;
void fragment() {
    vec2 uv = UV + vec2(0.0, TIME * flow_speed);
    vec4 s = texture(spray_tex, uv) * spray_tint;
    ALBEDO = s.rgb;
    EMISSION = s.rgb * brightness;
    ALPHA = s.a;
}