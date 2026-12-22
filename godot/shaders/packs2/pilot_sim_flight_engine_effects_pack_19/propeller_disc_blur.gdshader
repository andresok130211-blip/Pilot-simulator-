shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded;

uniform vec4 disc_tint : source_color = vec4(0.72, 0.82, 0.88, 0.22);
uniform float rotation_speed = 38.0;
uniform float blade_count = 3.0;
uniform float blade_width : hint_range(0.01, 0.35) = 0.09;
uniform float opacity : hint_range(0.0, 1.0) = 0.42;
uniform float radial_fade : hint_range(0.1, 8.0) = 1.8;

void fragment() {
    vec2 p = UV * 2.0 - 1.0;
    float radius = length(p);
    float angle = atan(p.y, p.x);
    float phase = angle * blade_count + TIME * rotation_speed;
    float blade = smoothstep(1.0 - blade_width, 1.0, cos(phase));
    float ring = smoothstep(0.04, 0.18, radius) * (1.0 - smoothstep(0.88, 1.0, radius));
    float alpha = blade * ring * pow(max(1.0 - radius, 0.0), radial_fade) * opacity;
    ALBEDO = disc_tint.rgb;
    ALPHA = alpha * disc_tint.a;
}
