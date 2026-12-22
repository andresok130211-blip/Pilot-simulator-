shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

uniform sampler2D pavement_albedo : source_color, repeat_enable;
uniform sampler2D pavement_normal : hint_normal, repeat_enable;
uniform float groove_frequency = 180.0;
uniform float groove_depth : hint_range(0.0, 0.08) = 0.018;
uniform float groove_direction = 0.0;
uniform float roughness_value : hint_range(0.0, 1.0) = 0.78;

void fragment() {
    vec2 uv = UV * 12.0;
    float along = UV.x * cos(groove_direction) + UV.y * sin(groove_direction);
    float groove = 0.5 + 0.5 * cos(along * groove_frequency * 6.28318);
    float groove_mask = smoothstep(0.82, 0.98, groove);
    ALBEDO = texture(pavement_albedo, uv).rgb * (1.0 - groove_mask * 0.08);
    NORMAL_MAP = texture(pavement_normal, uv).rgb;
    ROUGHNESS = mix(roughness_value, 0.94, groove_mask);
    METALLIC = 0.0;
    NORMAL = normalize(NORMAL + vec3(0.0, groove_mask * groove_depth, 0.0));
}
