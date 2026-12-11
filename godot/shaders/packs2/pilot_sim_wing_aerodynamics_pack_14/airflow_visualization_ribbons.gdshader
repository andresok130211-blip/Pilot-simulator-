shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_opaque;
uniform vec3 flow_color : source_color = vec3(0.18, 0.72, 1.0);
uniform float flow_speed = 1.2;
uniform float stripe_frequency = 18.0;
uniform float opacity : hint_range(0.0, 1.0) = 0.55;
void fragment() {
    float phase = UV.x * stripe_frequency - TIME * flow_speed;
    float bands = smoothstep(0.35, 0.48, sin(phase) * 0.5 + 0.5);
    float edge_fade = smoothstep(0.0, 0.12, UV.y) * (1.0 - smoothstep(0.88, 1.0, UV.y));
    float a = bands * edge_fade * opacity;
    ALBEDO = flow_color;
    EMISSION = flow_color * 0.35;
    ALPHA = a;
}