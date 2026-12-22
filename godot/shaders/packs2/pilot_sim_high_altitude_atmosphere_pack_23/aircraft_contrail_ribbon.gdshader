shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled;

uniform vec4 contrail_color : source_color = vec4(0.82, 0.90, 1.0, 0.42);
uniform float opacity = 0.42;
uniform float fade_start = 0.12;
uniform float edge_softness = 0.22;
uniform float breakup = 0.18;

void fragment() {
    float across = 1.0 - smoothstep(0.0, edge_softness, abs(UV.y - 0.5) * 2.0);
    float along = smoothstep(0.0, fade_start, UV.x) * (1.0 - smoothstep(0.72, 1.0, UV.x));
    float noise = 0.88 + 0.12 * sin(UV.x * 91.0 + sin(UV.y * 34.0));
    ALBEDO = contrail_color.rgb;
    ALPHA = contrail_color.a * opacity * across * along * mix(1.0, noise, breakup);
}
