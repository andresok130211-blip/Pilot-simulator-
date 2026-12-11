shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

uniform sampler2D blade_albedo : source_color;
uniform sampler2D blade_normal : hint_normal;
uniform float rotation_rate = 24.0;
uniform float rotation_phase = 0.0;
uniform float blade_roughness : hint_range(0.0, 1.0) = 0.34;
uniform float tip_wear : hint_range(0.0, 1.0) = 0.18;

void fragment() {
    vec3 base = texture(blade_albedo, UV).rgb;
    float tip = smoothstep(0.72, 1.0, UV.y) * tip_wear;
    ALBEDO = base * (1.0 - tip * 0.22);
    NORMAL_MAP = texture(blade_normal, UV).rgb;
    ROUGHNESS = blade_roughness + tip * 0.2;
    METALLIC = 0.38;
}

void vertex() {
    // Use this shader on a blade mesh whose pivot/orientation is handled by its parent node.
    // The phase uniform is intended to be driven by the aircraft propeller controller.
}
