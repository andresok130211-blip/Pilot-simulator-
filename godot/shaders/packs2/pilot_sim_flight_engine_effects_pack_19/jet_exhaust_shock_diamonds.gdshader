shader_type spatial;
render_mode blend_add, cull_disabled, unshaded;

uniform vec4 glow_color : source_color = vec4(1.0, 0.48, 0.16, 1.0);
uniform float diamond_count = 7.0;
uniform float exhaust_length = 5.0;
uniform float animation_speed = 1.8;
uniform float intensity : hint_range(0.0, 8.0) = 2.2;
uniform float edge_softness : hint_range(0.01, 0.5) = 0.16;

void fragment() {
    float x = UV.x * 2.0 - 1.0;
    float z = UV.y;
    float envelope = pow(max(1.0 - z, 0.0), 0.8);
    float phase = (z * diamond_count - TIME * animation_speed);
    float diamond = 1.0 - abs(fract(phase) * 2.0 - 1.0);
    float radial = 1.0 - smoothstep(0.18 + diamond * 0.34, 0.18 + diamond * 0.34 + edge_softness, abs(x));
    float core = exp(-abs(x) * 8.0) * 0.3;
    float glow = max(radial * envelope, core * envelope);
    ALBEDO = glow_color.rgb * glow * intensity;
    ALPHA = glow * glow_color.a;
}
