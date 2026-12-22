shader_type spatial;
render_mode blend_mix, depth_draw_never, unshaded, shadows_disabled, shadow_to_opacity;

uniform float opacity_gain : hint_range(0.0, 2.0) = 1.0;
uniform vec4 shadow_tint : source_color = vec4(0.0, 0.0, 0.0, 1.0);

void fragment() {
    ALBEDO = shadow_tint.rgb;
    ALPHA *= opacity_gain * shadow_tint.a;
}
