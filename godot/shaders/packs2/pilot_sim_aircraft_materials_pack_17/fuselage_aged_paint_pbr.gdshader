shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

uniform sampler2D paint_albedo : source_color;
uniform sampler2D paint_normal : hint_normal;
uniform sampler2D paint_roughness;
uniform sampler2D dirt_mask;
uniform vec4 paint_tint : source_color = vec4(0.82, 0.85, 0.88, 1.0);
uniform vec4 dirt_tint : source_color = vec4(0.19, 0.17, 0.14, 1.0);
uniform float dirt_strength : hint_range(0.0, 1.0) = 0.22;
uniform float roughness_fallback : hint_range(0.0, 1.0) = 0.34;

void fragment() {
    vec4 paint = texture(paint_albedo, UV) * paint_tint;
    float dirt = texture(dirt_mask, UV).r * dirt_strength;
    vec3 n = texture(paint_normal, UV).rgb;
    ALBEDO = mix(paint.rgb, dirt_tint.rgb, dirt);
    NORMAL_MAP = n;
    ROUGHNESS = max(texture(paint_roughness, UV).r, roughness_fallback * 0.35);
    METALLIC = 0.18;
}
