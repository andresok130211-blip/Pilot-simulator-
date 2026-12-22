shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

uniform float vibration_amplitude : hint_range(0.0, 0.025) = 0.002;
uniform float vibration_frequency = 42.0;
uniform float throttle = 0.65;
uniform float phase_offset = 0.0;

void vertex() {
    float amp = vibration_amplitude * clamp(throttle, 0.0, 1.0);
    float t = TIME * vibration_frequency + phase_offset;
    VERTEX.x += sin(t + VERTEX.y * 8.0) * amp;
    VERTEX.y += cos(t * 1.31 + VERTEX.x * 6.0) * amp * 0.35;
}
void fragment() {
    ALBEDO = vec3(0.22, 0.24, 0.25);
    ROUGHNESS = 0.48;
    METALLIC = 0.62;
}
