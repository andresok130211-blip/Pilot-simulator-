shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

uniform sampler2D marking_mask;
uniform sampler2D wear_noise;
uniform vec4 pavement_color : source_color = vec4(0.29, 0.3, 0.29, 1.0);
uniform vec4 marking_color : source_color = vec4(0.92, 0.9, 0.78, 1.0);
uniform float paint_coverage : hint_range(0.0, 1.0) = 1.0;
uniform float wear_strength : hint_range(0.0, 1.0) = 0.22;
uniform float wear_scale = 24.0;

void fragment() {
    float mask = texture(marking_mask, UV).r * paint_coverage;
    float wear = texture(wear_noise, UV * wear_scale).r;
    float remaining = mask * (1.0 - smoothstep(1.0 - wear_strength, 1.0, wear));
    ALBEDO = mix(pavement_color.rgb, marking_color.rgb, remaining);
    ROUGHNESS = mix(0.86, 0.72, remaining);
    METALLIC = 0.0;
}
