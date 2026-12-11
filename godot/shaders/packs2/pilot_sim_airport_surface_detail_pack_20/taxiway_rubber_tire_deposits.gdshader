shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

uniform sampler2D rubber_mask;
uniform sampler2D surface_albedo : source_color;
uniform vec4 rubber_tint : source_color = vec4(0.075, 0.073, 0.068, 1.0);
uniform float deposit_strength : hint_range(0.0, 1.0) = 0.62;
uniform float mask_contrast : hint_range(0.2, 4.0) = 1.35;
uniform float rubber_roughness : hint_range(0.0, 1.0) = 0.72;

void fragment() {
    float mask = pow(clamp(texture(rubber_mask, UV).r, 0.0, 1.0), mask_contrast) * deposit_strength;
    ALBEDO = mix(texture(surface_albedo, UV).rgb, rubber_tint.rgb, mask);
    ROUGHNESS = mix(0.84, rubber_roughness, mask);
    METALLIC = 0.0;
}
