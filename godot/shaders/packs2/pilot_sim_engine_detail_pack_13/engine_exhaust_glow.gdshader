shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque;
uniform vec3 core_color : source_color = vec3(1.0, 0.72, 0.34);
uniform vec3 outer_color : source_color = vec3(1.0, 0.19, 0.035);
uniform float emission_power : hint_range(0.0, 20.0) = 7.0;
uniform float flicker_amount : hint_range(0.0, 1.0) = 0.12;
void fragment() {
    float radial = clamp(1.0 - length(UV - vec2(0.5, 0.5)) * 1.8, 0.0, 1.0);
    float flicker = 1.0 - flicker_amount * (0.5 + 0.5 * sin(TIME * 23.0));
    vec3 c = mix(outer_color, core_color, pow(radial, 2.0));
    ALBEDO = c;
    EMISSION = c * radial * emission_power * flicker;
    ALPHA = radial * 0.85;
}