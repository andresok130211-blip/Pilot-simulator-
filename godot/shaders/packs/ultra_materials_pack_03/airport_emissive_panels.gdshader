shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_opaque, cull_back;

uniform sampler2D panel_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform vec3 light_color : source_color = vec3(0.78, 0.88, 1.0);
uniform float intensity : hint_range(0.0, 20.0) = 3.0;
uniform float flicker_amount : hint_range(0.0, 0.2) = 0.0;
uniform float alpha : hint_range(0.0, 1.0) = 1.0;

void fragment() {
    vec4 tex = texture(panel_tex, UV);
    float pulse = 1.0 + sin(TIME * 7.0) * flicker_amount;
    ALBEDO = tex.rgb * light_color;
    EMISSION = tex.rgb * light_color * intensity * pulse;
    ALPHA = tex.a * alpha;
}
