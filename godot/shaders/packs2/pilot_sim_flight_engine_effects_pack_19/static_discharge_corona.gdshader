shader_type spatial;
render_mode blend_add, cull_disabled, unshaded;

uniform vec4 discharge_color : source_color = vec4(0.42, 0.72, 1.0, 1.0);
uniform float pulse_speed = 9.0;
uniform float intensity : hint_range(0.0, 10.0) = 2.0;
uniform float edge_width : hint_range(0.001, 0.2) = 0.035;
uniform float flicker_amount : hint_range(0.0, 1.0) = 0.35;

void fragment() {
    float edge = min(min(UV.x, 1.0 - UV.x), min(UV.y, 1.0 - UV.y));
    float line = 1.0 - smoothstep(edge_width, edge_width * 2.5, edge);
    float flicker = 1.0 - flicker_amount * (0.5 + 0.5 * sin(TIME * pulse_speed + UV.x * 27.0));
    float pulse = 0.65 + 0.35 * sin(TIME * pulse_speed * 0.37);
    float glow = line * flicker * pulse;
    ALBEDO = discharge_color.rgb * glow * intensity;
    ALPHA = glow * discharge_color.a;
}
