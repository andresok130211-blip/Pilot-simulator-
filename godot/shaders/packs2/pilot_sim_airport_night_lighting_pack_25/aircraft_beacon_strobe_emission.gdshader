shader_type spatial;
render_mode unshaded, cull_disabled;

uniform vec4 beacon_color : source_color = vec4(1.0, 0.08, 0.035, 1.0);
uniform float emission_energy : hint_range(0.0, 60.0) = 24.0;
uniform float flash_rate : hint_range(0.1, 8.0) = 1.2;
uniform float flash_width : hint_range(0.01, 0.5) = 0.08;
uniform float secondary_flash : hint_range(0.0, 1.0) = 0.0;

void fragment() {
    float phase = fract(TIME * flash_rate);
    float main_flash = 1.0 - smoothstep(flash_width, flash_width + 0.035, phase);
    float second_phase = fract(TIME * flash_rate + 0.18);
    float second = (1.0 - smoothstep(flash_width * 0.55, flash_width * 0.55 + 0.025, second_phase)) * secondary_flash;
    float pulse = max(main_flash, second);
    ALBEDO = beacon_color.rgb;
    EMISSION = beacon_color.rgb * emission_energy * pulse;
}
