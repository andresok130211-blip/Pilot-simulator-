shader_type spatial;
render_mode unshaded, blend_mix;
uniform sampler2D lens_texture : source_color, filter_linear_mipmap;
uniform vec4 tint : source_color = vec4(1.0, 0.92, 0.76, 1.0);
uniform float emission : hint_range(0.0, 40.0) = 12.0;
void fragment() {
    vec4 t = texture(lens_texture, UV) * tint;
    ALBEDO = t.rgb;
    EMISSION = t.rgb * emission;
    ALPHA = t.a;
}