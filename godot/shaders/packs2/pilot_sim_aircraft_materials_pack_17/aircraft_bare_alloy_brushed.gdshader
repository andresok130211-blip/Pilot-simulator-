shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

uniform sampler2D brushed_normal : hint_normal, repeat_enable;
uniform sampler2D alloy_variation;
uniform vec4 alloy_tint : source_color = vec4(0.62, 0.67, 0.7, 1.0);
uniform float brush_scale = 18.0;
uniform float brush_speed_bias = 0.0;
uniform float roughness_value : hint_range(0.05, 1.0) = 0.28;
uniform float anisotropy_value : hint_range(0.0, 1.0) = 0.65;

void fragment() {
    vec2 uv = UV * vec2(brush_scale * 3.0, brush_scale) + vec2(brush_speed_bias, 0.0);
    vec3 n = texture(brushed_normal, uv).rgb;
    float variation = texture(alloy_variation, UV * 4.0).r;
    ALBEDO = alloy_tint.rgb * mix(0.88, 1.08, variation);
    NORMAL_MAP = n;
    ROUGHNESS = roughness_value;
    METALLIC = 0.92;
    ANISOTROPY = anisotropy_value;
}
