shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded;

uniform sampler2D scene_color : hint_screen_texture, repeat_disable, filter_linear;
uniform float drop_density : hint_range(2.0, 40.0) = 18.0;
uniform float drop_size : hint_range(0.005, 0.08) = 0.028;
uniform float flow_speed : hint_range(0.0, 1.0) = 0.18;
uniform float distortion : hint_range(0.0, 0.04) = 0.012;
uniform float opacity : hint_range(0.0, 1.0) = 0.7;

float hash21(vec2 p) {
    p = fract(p * vec2(123.34, 456.21));
    p += dot(p, p + 45.32);
    return fract(p.x * p.y);
}

void fragment() {
    vec2 uv = SCREEN_UV;
    vec2 grid = uv * drop_density;
    vec2 cell = floor(grid);
    vec2 f = fract(grid) - 0.5;
    float seed = hash21(cell);
    float drift = TIME * flow_speed * (0.35 + seed);
    f.y += fract(drift + seed) - 0.5;
    float radius = drop_size * (0.55 + seed * 0.8);
    float d = length(vec2(f.x * 0.78, f.y));
    float drop = 1.0 - smoothstep(radius * 0.55, radius, d);
    vec2 offset = normalize(f + vec2(0.0001)) * drop * distortion;
    vec3 base = textureLod(scene_color, clamp(uv + offset, vec2(0.001), vec2(0.999)), 0.0).rgb;
    vec3 refracted = textureLod(scene_color, clamp(uv - offset * 0.7, vec2(0.001), vec2(0.999)), 0.0).rgb;
    ALBEDO = mix(base, refracted * 1.08, drop * opacity);
    ALPHA = drop * opacity * 0.35;
}
