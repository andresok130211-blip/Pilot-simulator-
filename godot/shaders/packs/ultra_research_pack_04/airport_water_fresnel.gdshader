shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

uniform sampler2D water_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D detail_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform vec3 deep_color : source_color = vec3(0.025, 0.075, 0.095);
uniform vec3 shallow_color : source_color = vec3(0.16, 0.29, 0.31);
uniform vec3 reflection_tint : source_color = vec3(0.72, 0.84, 0.92);
uniform float normal_strength : hint_range(0.0, 2.0) = 0.75;
uniform float roughness : hint_range(0.0, 1.0) = 0.12;
uniform float metallic : hint_range(0.0, 1.0) = 0.18;
uniform float wave_speed = 0.035;
uniform float fresnel_power : hint_range(1.0, 8.0) = 5.0;
uniform float shallow_depth : hint_range(0.1, 10.0) = 2.0;

void fragment() {
    vec2 uv1 = UV * 2.0 + vec2(TIME * wave_speed, TIME * wave_speed * 0.63);
    vec2 uv2 = UV * 3.7 - vec2(TIME * wave_speed * 0.72, TIME * wave_speed);
    vec3 n1 = texture(water_normal, uv1).rgb * 2.0 - 1.0;
    vec3 n2 = texture(detail_normal, uv2).rgb * 2.0 - 1.0;
    vec3 n = normalize(vec3((n1.xy + n2.xy) * normal_strength, max(0.2, n1.z + n2.z)));
    NORMAL_MAP = n * 0.5 + 0.5;

    float fresnel = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), fresnel_power);
    float depth_factor = clamp(VERTEX.z / shallow_depth, 0.0, 1.0);
    ALBEDO = mix(shallow_color, deep_color, depth_factor) * mix(vec3(1.0), reflection_tint, fresnel * 0.45);
    ROUGHNESS = roughness;
    METALLIC = metallic;
    SPECULAR = 0.8;
}
