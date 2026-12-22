shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

uniform float flex_amplitude : hint_range(0.0, 0.15) = 0.025;
uniform float load_factor = 1.0;
uniform float flex_frequency = 0.7;
uniform float phase_offset = 0.0;
uniform vec4 surface_color : source_color = vec4(0.68, 0.72, 0.76, 1.0);

void vertex() {
    // UV.x should run from wing root (0) to wing tip (1).
    float span = clamp(UV.x, 0.0, 1.0);
    float bend = span * span * flex_amplitude * load_factor;
    VERTEX.y += bend * sin(TIME * flex_frequency + phase_offset);
}
void fragment() {
    ALBEDO = surface_color.rgb;
    ROUGHNESS = 0.36;
    METALLIC = 0.24;
}
