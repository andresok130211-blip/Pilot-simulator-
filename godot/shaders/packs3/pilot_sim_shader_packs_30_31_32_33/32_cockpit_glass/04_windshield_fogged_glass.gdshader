shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled;
uniform sampler2D fog_noise : filter_linear, repeat_enable;
uniform vec4 fog_tint : source_color = vec4(0.82, 0.89, 0.92, 0.35);
uniform float fog_amount : hint_range(0.0, 1.0) = 0.25;
uniform float noise_scale = 7.0;
void fragment() {
    float n = texture(fog_noise, UV * noise_scale).r;
    float fog = fog_amount * smoothstep(0.2, 0.85, n);
    ALBEDO = fog_tint.rgb;
    ROUGHNESS = 0.7;
    ALPHA = fog * fog_tint.a;
}