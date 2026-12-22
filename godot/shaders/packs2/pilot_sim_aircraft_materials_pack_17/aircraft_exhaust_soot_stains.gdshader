shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

uniform sampler2D soot_mask;
uniform sampler2D surface_albedo : source_color;
uniform vec4 soot_color : source_color = vec4(0.075, 0.07, 0.065, 1.0);
uniform float soot_strength : hint_range(0.0, 1.0) = 0.7;
uniform float soot_contrast : hint_range(0.2, 4.0) = 1.4;
uniform float soot_roughness : hint_range(0.0, 1.0) = 0.88;

void fragment() {
    float mask = pow(clamp(texture(soot_mask, UV).r, 0.0, 1.0), soot_contrast) * soot_strength;
    vec3 base = texture(surface_albedo, UV).rgb;
    ALBEDO = mix(base, soot_color.rgb, mask);
    ROUGHNESS = mix(0.32, soot_roughness, mask);
    METALLIC = mix(0.3, 0.02, mask);
}
