shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled;

uniform vec3 fog_color : source_color = vec3(0.68, 0.73, 0.78);
uniform float fog_density : hint_range(0.0, 1.0) = 0.32;
uniform float noise_scale = 3.0;
uniform sampler2D fog_noise : repeat_enable, filter_linear;
uniform float drift_speed = 0.018;

void fragment() {
    vec2 uv = UV;
    vec2 drift_uv = uv * noise_scale + vec2(TIME * drift_speed, TIME * drift_speed * 0.31);
    float n = texture(fog_noise, drift_uv).r;
    float vertical = smoothstep(0.02, 0.72, uv.y) * (1.0 - smoothstep(0.78, 1.0, uv.y));
    float density = fog_density * vertical * smoothstep(0.18, 0.86, n);
    ALBEDO = fog_color;
    ALPHA = density * 0.72;
}
