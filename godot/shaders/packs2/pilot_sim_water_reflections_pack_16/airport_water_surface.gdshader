shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

uniform vec4 water_color : source_color = vec4(0.025, 0.12, 0.17, 0.82);
uniform sampler2D normal_map_a : hint_normal, repeat_enable;
uniform sampler2D normal_map_b : hint_normal, repeat_enable;
uniform float normal_scale = 0.045;
uniform float wave_speed = 0.035;
uniform float roughness_value : hint_range(0.02, 1.0) = 0.12;
uniform float metallic_value : hint_range(0.0, 1.0) = 0.08;

void fragment() {
    vec2 uv_a = UV * 5.0 + vec2(TIME * wave_speed, TIME * wave_speed * 0.37);
    vec2 uv_b = UV * 8.0 + vec2(-TIME * wave_speed * 0.61, TIME * wave_speed * 0.29);
    vec3 n_a = texture(normal_map_a, uv_a).rgb * 2.0 - 1.0;
    vec3 n_b = texture(normal_map_b, uv_b).rgb * 2.0 - 1.0;
    NORMAL_MAP = normalize(mix(n_a, n_b, 0.5));
    NORMAL_MAP_DEPTH = normal_scale;
    ALBEDO = water_color.rgb;
    ALPHA = water_color.a;
    ROUGHNESS = roughness_value;
    METALLIC = metallic_value;
}
