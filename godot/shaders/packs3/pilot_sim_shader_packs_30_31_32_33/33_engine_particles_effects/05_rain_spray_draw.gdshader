shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;
uniform sampler2D spray_texture : source_color, filter_linear, repeat_enable;
uniform vec4 spray_color : source_color = vec4(0.72, 0.84, 0.94, 0.42);
uniform float brightness : hint_range(0.0, 8.0) = 1.4;
void fragment() {
    vec4 s = texture(spray_texture, UV) * spray_color;
    ALBEDO = s.rgb;
    EMISSION = s.rgb * brightness;
    ALPHA = s.a;
}