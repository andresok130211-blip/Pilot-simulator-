shader_type spatial;
render_mode unshaded, cull_front, depth_draw_never, fog_disabled;

uniform sampler2D noise_tex : repeat_enable, filter_linear;
uniform vec3 horizon_color : source_color = vec3(0.48, 0.52, 0.58);
uniform vec3 storm_color : source_color = vec3(0.105, 0.125, 0.16);
uniform vec3 cloud_light_color : source_color = vec3(0.42, 0.45, 0.49);
uniform float cloud_coverage : hint_range(0.0, 1.0) = 0.62;
uniform float cloud_density : hint_range(0.1, 4.0) = 1.45;
uniform float cloud_scale = 2.4;
uniform float wind_speed = 0.012;
uniform float time_scale = 1.0;

void fragment() {
    vec2 uv = UV;
    float horizon = smoothstep(0.02, 0.62, uv.y);
    vec2 p = uv * cloud_scale + vec2(TIME * wind_speed * time_scale, 0.0);
    float n1 = texture(noise_tex, p).r;
    float n2 = texture(noise_tex, p * 2.13 + vec2(0.17, -0.11)).r;
    float clouds = smoothstep(cloud_coverage - 0.22, cloud_coverage + 0.18,
                              n1 * 0.72 + n2 * 0.28);
    clouds = pow(clouds, cloud_density);
    vec3 sky = mix(horizon_color, storm_color, horizon);
    vec3 col = mix(sky, cloud_light_color, clouds * horizon);
    col = mix(col, storm_color, smoothstep(0.72, 1.0, uv.y) * 0.28);
    ALBEDO = col;
    ALPHA = 1.0;
}
