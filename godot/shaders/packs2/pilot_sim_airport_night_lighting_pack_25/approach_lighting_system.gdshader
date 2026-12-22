shader_type spatial;
render_mode unshaded, cull_disabled;

uniform vec4 approach_color : source_color = vec4(1.0, 0.82, 0.58, 1.0);
uniform float emission_energy : hint_range(0.0, 40.0) = 9.0;
uniform float sequence_speed : hint_range(0.0, 12.0) = 3.0;
uniform float sequence_depth : hint_range(0.0, 1.0) = 0.25;
uniform float use_sequenced_flash : hint_range(0.0, 1.0) = 0.0;

void fragment() {
    float phase = fract(TIME * sequence_speed - UV.x);
    float traveling = 1.0 - smoothstep(0.0, 0.22, min(phase, 1.0 - phase));
    float level = mix(1.0, 1.0 - sequence_depth + sequence_depth * traveling, use_sequenced_flash);
    ALBEDO = approach_color.rgb;
    EMISSION = approach_color.rgb * emission_energy * level;
    ALPHA = approach_color.a;
}
