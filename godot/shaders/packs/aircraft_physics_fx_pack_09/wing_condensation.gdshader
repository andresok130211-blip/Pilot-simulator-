shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded;
uniform sampler2D noise_texture : repeat_enable, filter_linear;
uniform vec4 vapor_color : source_color = vec4(0.82, 0.9, 1.0, 0.42);
uniform float density : hint_range(0.0, 2.0) = 0.7;
uniform float breakup : hint_range(0.0, 2.0) = 0.45;
uniform float scroll_speed = 0.18;
uniform float fresnel_power : hint_range(0.5, 8.0) = 2.5;
varying vec3 view_normal;
void vertex() {
    view_normal = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
    vec2 uv = UV + vec2(TIME * scroll_speed, 0.0);
    float n = texture(noise_texture, uv * 3.0).r;
    float bands = smoothstep(0.38, 0.72, sin(UV.y * 42.0 + n * 5.0) * 0.5 + 0.5);
    float mask = bands * smoothstep(0.15, 0.8, n + (1.0 - breakup) * 0.25);
    float fresnel = pow(1.0 - clamp(abs(normalize(view_normal).z), 0.0, 1.0), fresnel_power);
    ALBEDO = vapor_color.rgb;
    ALPHA = clamp(mask * density * vapor_color.a * (0.45 + fresnel), 0.0, 0.85);
}