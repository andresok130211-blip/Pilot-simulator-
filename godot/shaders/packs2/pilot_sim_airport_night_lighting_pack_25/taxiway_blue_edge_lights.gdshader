shader_type spatial;
render_mode unshaded, cull_disabled;

uniform vec4 taxi_color : source_color = vec4(0.12, 0.38, 1.0, 1.0);
uniform float emission_energy : hint_range(0.0, 35.0) = 7.0;
uniform float flicker_amount : hint_range(0.0, 0.2) = 0.015;
uniform float flicker_speed : hint_range(0.0, 30.0) = 11.0;

void fragment() {
    float flicker = 1.0 - flicker_amount * (0.5 + 0.5 * sin(TIME * flicker_speed + UV.x * 13.0));
    ALBEDO = taxi_color.rgb;
    EMISSION = taxi_color.rgb * emission_energy * flicker;
    ALPHA = taxi_color.a;
}
