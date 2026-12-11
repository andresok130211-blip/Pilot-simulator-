shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded;

uniform vec4 ring_color : source_color = vec4(0.72, 0.84, 0.9, 0.65);
uniform float ring_scale = 18.0;
uniform float ring_speed = 1.4;
uniform float ring_width = 0.035;
uniform float opacity : hint_range(0.0, 1.0) = 0.65;

void fragment() {
    vec2 cell = fract(UV * ring_scale) - 0.5;
    float radius = length(cell);
    float phase = fract(TIME * ring_speed + dot(floor(UV * ring_scale), vec2(0.37, 0.61)));
    float ring_radius = phase * 0.48;
    float ring = 1.0 - smoothstep(ring_width, ring_width * 2.0, abs(radius - ring_radius));
    float fade = 1.0 - phase;
    ALBEDO = ring_color.rgb;
    ALPHA = ring * fade * opacity * ring_color.a;
}
