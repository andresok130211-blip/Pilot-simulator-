shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

uniform sampler2D wear_mask;
uniform sampler2D base_texture : source_color;
uniform vec4 paint_tint : source_color = vec4(0.78, 0.8, 0.82, 1.0);
uniform vec4 worn_metal_tint : source_color = vec4(0.48, 0.52, 0.55, 1.0);
uniform float wear_amount : hint_range(0.0, 1.0) = 0.45;
uniform float edge_emphasis : hint_range(0.2, 4.0) = 1.8;

void fragment() {
    float wear = clamp(texture(wear_mask, UV).r * wear_amount * edge_emphasis, 0.0, 1.0);
    vec3 base = texture(base_texture, UV).rgb * paint_tint.rgb;
    ALBEDO = mix(base, worn_metal_tint.rgb, wear);
    ROUGHNESS = mix(0.3, 0.58, wear);
    METALLIC = mix(0.2, 0.78, wear);
}
