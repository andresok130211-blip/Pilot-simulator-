shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

uniform vec4 concrete_color : source_color = vec4(0.48, 0.49, 0.47, 1.0);
uniform vec4 joint_color : source_color = vec4(0.19, 0.2, 0.19, 1.0);
uniform float joint_frequency = 8.0;
uniform float joint_width : hint_range(0.001, 0.08) = 0.012;
uniform float joint_variation = 0.18;
uniform float roughness_value : hint_range(0.0, 1.0) = 0.86;

void fragment() {
    vec2 grid = abs(fract(UV * joint_frequency) - 0.5);
    float line_distance = min(grid.x, grid.y);
    float jitter = sin(floor(UV.x * joint_frequency) * 12.7 + floor(UV.y * joint_frequency) * 4.1) * joint_variation;
    float joint = 1.0 - smoothstep(joint_width, joint_width * 1.8, line_distance + jitter * joint_width);
    ALBEDO = mix(concrete_color.rgb, joint_color.rgb, joint);
    ROUGHNESS = mix(roughness_value, 0.96, joint);
    METALLIC = 0.0;
}
