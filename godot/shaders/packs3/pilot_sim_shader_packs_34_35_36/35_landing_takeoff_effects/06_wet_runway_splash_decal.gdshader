shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;
uniform sampler2D splash_mask : filter_linear_mipmap, repeat_enable;
uniform vec4 splash_color : source_color = vec4(0.72, 0.84, 0.94, 0.42);
uniform float opacity : hint_range(0.0, 1.0) = 0.45;
void fragment() {
    float m = texture(splash_mask, UV).r;
    ALBEDO = splash_color.rgb;
    ALPHA = m * splash_color.a * opacity;
}