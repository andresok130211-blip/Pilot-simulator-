shader_type spatial;
render_mode unshaded;
uniform vec4 lamp_color : source_color = vec4(0.12, 1.0, 0.28, 1.0);
uniform float energy : hint_range(0.0, 25.0) = 6.0;
uniform float variation : hint_range(0.0, 0.4) = 0.05;
void fragment() {
    float flicker = 1.0 - variation + variation * (0.5 + 0.5 * sin(TIME * 2.7 + UV.x * 17.0));
    ALBEDO = lamp_color.rgb;
    EMISSION = lamp_color.rgb * energy * flicker;
}