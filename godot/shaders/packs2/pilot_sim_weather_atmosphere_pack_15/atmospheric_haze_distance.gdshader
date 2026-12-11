shader_type spatial;
render_mode unshaded, fog_disabled, depth_draw_never;

uniform sampler2D screen_texture : hint_screen_texture, filter_linear;
uniform sampler2D depth_texture : hint_depth_texture, filter_nearest;
uniform vec3 haze_color : source_color = vec3(0.72, 0.76, 0.81);
uniform float haze_start = 0.12;
uniform float haze_end = 0.92;
uniform float haze_strength : hint_range(0.0, 1.0) = 0.48;

void fragment() {
    vec2 uv = SCREEN_UV;
    float raw_depth = texture(depth_texture, uv).r;
    vec3 scene = texture(screen_texture, uv).rgb;
    float distance_factor = smoothstep(haze_start, haze_end, 1.0 - raw_depth);
    float haze = distance_factor * haze_strength;
    ALBEDO = mix(scene, haze_color, haze);
}
