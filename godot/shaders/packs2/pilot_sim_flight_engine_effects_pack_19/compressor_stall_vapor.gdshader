shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded;

uniform sampler2D vapor_noise;
uniform vec4 vapor_color : source_color = vec4(0.78, 0.88, 0.94, 0.5);
uniform float flow_speed = 0.12;
uniform float swirl_scale = 5.0;
uniform float density : hint_range(0.0, 1.0) = 0.42;
uniform float breakup : hint_range(0.0, 1.0) = 0.35;

void fragment() {
    vec2 uv = UV * swirl_scale;
    float n1 = texture(vapor_noise, uv + vec2(TIME * flow_speed, 0.0)).r;
    float n2 = texture(vapor_noise, uv * 1.7 - vec2(0.0, TIME * flow_speed * 0.7)).r;
    float swirl = abs(n1 - n2);
    float shape = smoothstep(0.28, 0.72, swirl + (1.0 - UV.y) * 0.18);
    float alpha = shape * density * (1.0 - breakup * n2);
    ALBEDO = vapor_color.rgb;
    ALPHA = alpha * vapor_color.a;
}
