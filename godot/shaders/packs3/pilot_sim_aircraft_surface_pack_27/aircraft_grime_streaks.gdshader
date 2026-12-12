shader_type spatial;
render_mode diffuse_burley;

uniform sampler2D clean_albedo : source_color, repeat_enable;
uniform sampler2D grime_mask : hint_default_black, repeat_enable;
uniform sampler2D surface_normal : hint_normal, repeat_enable;
uniform vec4 grime_color : source_color = vec4(0.22, 0.21, 0.19, 1.0);
uniform float grime_strength : hint_range(0.0, 1.0) = 0.35;
uniform float streak_scale : hint_range(0.1, 30.0) = 5.0;
uniform float uv_scale : hint_range(0.01, 50.0) = 1.0;

void fragment() {
    vec2 uv = UV * uv_scale;
    float mask = texture(grime_mask, uv * vec2(1.0, streak_scale)).r * grime_strength;
    ALBEDO = mix(texture(clean_albedo, uv).rgb, grime_color.rgb, mask);
    NORMAL_MAP = texture(surface_normal, uv).rgb;
    ROUGHNESS = mix(0.4, 0.86, mask);
    METALLIC = 0.0;
}
