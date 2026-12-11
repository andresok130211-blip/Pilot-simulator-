shader_type spatial;
render_mode blend_mix;

uniform sampler2D snow_noise : repeat_enable, filter_linear;
uniform sampler2D snow_normal : hint_normal, repeat_enable, filter_linear;
uniform vec3 snow_color : source_color = vec3(0.82, 0.88, 0.94);
uniform float snow_amount : hint_range(0.0, 1.0) = 0.35;
uniform float snow_line : hint_range(-1.0, 1.0) = 0.35;
uniform float noise_scale = 7.0;
uniform float surface_slope_bias = 0.45;

void fragment() {
    float n = texture(snow_noise, UV * noise_scale).r;
    float upward = dot(normalize(NORMAL), vec3(0.0, 1.0, 0.0));
    float deposit = smoothstep(snow_line - 0.16, snow_line + 0.16,
                               upward + (n - 0.5) * 0.28);
    deposit *= snow_amount * smoothstep(0.0, 0.35, upward + surface_slope_bias);
    ALBEDO = mix(ALBEDO, snow_color, deposit);
    NORMAL_MAP = texture(snow_normal, UV * noise_scale).rgb;
    NORMAL_MAP_DEPTH = deposit * 0.28;
    ROUGHNESS = mix(ROUGHNESS, 0.94, deposit);
    METALLIC = mix(METALLIC, 0.0, deposit);
}
