shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;
uniform sampler2D vapor_noise : source_color, filter_linear_mipmap, repeat_enable;
uniform vec4 vapor_color : source_color = vec4(0.78, 0.86, 0.94, 0.26);
uniform float noise_scale = 4.0;
uniform float flow_speed = 0.08;
uniform float intensity : hint_range(0.0, 5.0) = 0.9;
void fragment() {
    vec2 uv = UV * noise_scale + vec2(TIME * flow_speed, 0.0);
    float n = texture(vapor_noise, uv).r;
    float mask = smoothstep(0.35, 0.75, n) * (1.0 - smoothstep(0.75, 1.0, UV.y));
    ALBEDO = vapor_color.rgb;
    EMISSION = vapor_color.rgb * intensity * mask;
    ALPHA = vapor_color.a * mask;
}