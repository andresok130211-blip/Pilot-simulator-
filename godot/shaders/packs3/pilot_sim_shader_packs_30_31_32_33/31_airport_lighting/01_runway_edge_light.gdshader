shader_type spatial;
render_mode unshaded, blend_mix;
uniform vec4 light_color : source_color = vec4(0.72, 0.86, 1.0, 1.0);
uniform float emission_energy : hint_range(0.0, 30.0) = 8.0;
uniform float pulse_amount : hint_range(0.0, 0.5) = 0.04;
uniform float pulse_speed : hint_range(0.0, 10.0) = 1.0;
void fragment() {
    float pulse = 1.0 - pulse_amount + pulse_amount * sin(TIME * pulse_speed);
    ALBEDO = light_color.rgb;
    EMISSION = light_color.rgb * emission_energy * pulse;
    ALPHA = light_color.a;
}