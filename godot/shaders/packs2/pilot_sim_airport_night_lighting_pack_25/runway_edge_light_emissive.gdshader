shader_type spatial;
render_mode unshaded, cull_disabled;

uniform vec4 light_color : source_color = vec4(0.72, 0.86, 1.0, 1.0);
uniform float emission_energy : hint_range(0.0, 40.0) = 8.0;
uniform float pulse_amount : hint_range(0.0, 1.0) = 0.0;
uniform float pulse_speed : hint_range(0.0, 20.0) = 2.0;
uniform float visibility_distance : hint_range(1.0, 5000.0) = 1200.0;

void fragment() {
    float pulse = mix(1.0, 0.72 + 0.28 * sin(TIME * pulse_speed), pulse_amount);
    float distance_fade = 1.0 - smoothstep(visibility_distance * 0.65, visibility_distance, length(VERTEX));
    ALBEDO = light_color.rgb;
    EMISSION = light_color.rgb * emission_energy * pulse * distance_fade;
    ALPHA = light_color.a;
}
