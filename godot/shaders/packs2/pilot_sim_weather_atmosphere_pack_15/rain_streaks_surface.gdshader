shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

uniform sampler2D rain_normal : hint_normal, repeat_enable, filter_linear;
uniform sampler2D rain_mask : hint_default_white, repeat_enable, filter_linear;
uniform vec3 rain_tint : source_color = vec3(0.62, 0.72, 0.82);
uniform float rain_amount : hint_range(0.0, 1.0) = 0.55;
uniform float streak_scale = 1.0;
uniform float wind_angle = 0.12;
uniform float flow_speed = 1.8;

void fragment() {
    vec2 uv = UV * vec2(streak_scale, streak_scale * 2.8);
    uv.x += uv.y * wind_angle;
    uv.y -= TIME * flow_speed;
    vec3 n = texture(rain_normal, uv).rgb;
    float mask = texture(rain_mask, uv).r;
    NORMAL_MAP = n;
    NORMAL_MAP_DEPTH = 0.42 * rain_amount;
    float drops = mask * rain_amount;
    ALBEDO = mix(ALBEDO, rain_tint, drops * 0.12);
    ROUGHNESS = mix(ROUGHNESS, 0.16, drops);
    METALLIC = 0.0;
}
