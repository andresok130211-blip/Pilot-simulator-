shader_type canvas_item;
render_mode unshaded, blend_mix;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float rain_intensity : hint_range(0.0, 1.0) = 0.55;
uniform float droplet_scale : hint_range(8.0, 100.0) = 42.0;
uniform float rain_speed : hint_range(0.0, 4.0) = 0.8;
uniform float wind_angle = 0.12;
uniform float refraction_strength : hint_range(0.0, 0.04) = 0.012;
uniform float streak_strength : hint_range(0.0, 1.0) = 0.45;
uniform float glass_dirt : hint_range(0.0, 0.25) = 0.018;

float hash21(vec2 p) {
    p = fract(p * vec2(123.34, 456.21));
    p += dot(p, p + 45.32);
    return fract(p.x * p.y);
}
float noise2(vec2 p) {
    vec2 i = floor(p), f = fract(p);
    f = f*f*(3.0-2.0*f);
    return mix(mix(hash21(i),hash21(i+vec2(1.0,0.0)),f.x),
               mix(hash21(i+vec2(0.0,1.0)),hash21(i+vec2(1.0,1.0)),f.x),f.y);
}
void fragment() {
    vec2 uv = SCREEN_UV;
    vec2 flow = vec2(wind_angle, 1.0) * TIME * rain_speed;
    vec2 p = uv * droplet_scale;
    vec2 cell = floor(p + flow);
    vec2 f = fract(p + flow) - 0.5;
    float rnd = hash21(cell);
    vec2 center = vec2((hash21(cell + 7.1)-0.5)*0.48, (hash21(cell+19.7)-0.5)*0.48);
    float radius = mix(0.07, 0.22, rnd);
    float drop = 1.0 - smoothstep(radius*0.55, radius, length((f-center)*vec2(1.0,1.35)));
    float streak = exp(-abs(f.x-center.x)*55.0) *
                   smoothstep(0.45,0.05,abs(f.y-center.y)) *
                   step(0.72,rnd) * streak_strength;
    float mask = clamp((drop + streak) * rain_intensity, 0.0, 1.0);
    float grain = noise2(uv * 850.0 + TIME * 0.1) - 0.5;
    vec2 offset = (f-center) * mask * refraction_strength;
    vec3 refracted = texture(screen_tex, clamp(uv + offset, vec2(0.001), vec2(0.999))).rgb;
    float highlight = mask * (0.28 + 0.22 * max(grain,0.0));
    vec3 result = mix(texture(screen_tex, uv).rgb, refracted, mask);
    result += vec3(highlight);
    result *= 1.0 - glass_dirt * noise2(uv * 250.0);
    COLOR = vec4(result, mask * 0.9);
}
