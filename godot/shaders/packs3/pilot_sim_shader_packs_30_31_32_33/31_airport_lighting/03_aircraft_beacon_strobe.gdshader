shader_type spatial;
render_mode unshaded, blend_add;
uniform vec4 strobe_color : source_color = vec4(1.0, 0.08, 0.025, 1.0);
uniform float energy : hint_range(0.0, 60.0) = 24.0;
uniform float flash_rate : hint_range(0.2, 8.0) = 1.8;
uniform float flash_width : hint_range(0.02, 0.5) = 0.12;
void fragment() {
    float phase = fract(TIME * flash_rate);
    float flash = 1.0 - smoothstep(flash_width * 0.35, flash_width, phase);
    ALBEDO = strobe_color.rgb;
    EMISSION = strobe_color.rgb * energy * flash;
    ALPHA = flash;
}