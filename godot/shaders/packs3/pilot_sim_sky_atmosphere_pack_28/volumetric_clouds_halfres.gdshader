shader_type sky;
render_mode use_half_res_pass;

uniform vec3 sky_top : source_color = vec3(0.12, 0.32, 0.58);
uniform vec3 sky_horizon : source_color = vec3(0.62, 0.72, 0.78);
uniform vec3 cloud_color : source_color = vec3(0.88, 0.91, 0.94);
uniform float cloud_coverage : hint_range(0.0, 1.0) = 0.58;
uniform float cloud_scale : hint_range(1.0, 80.0) = 18.0;
uniform float cloud_softness : hint_range(0.01, 0.5) = 0.16;
uniform float cloud_speed : hint_range(0.0, 0.2) = 0.012;

float hash(vec2 p) {
    return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}
float noise2(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
               mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
float fbm(vec2 p) {
    float v = 0.0;
    float a = 0.5;
    for (int i = 0; i < 4; i++) {
        v += noise2(p) * a;
        p = p * 2.03 + 17.1;
        a *= 0.5;
    }
    return v;
}
void sky() {
    vec3 dir = normalize(EYEDIR);
    if (AT_HALF_RES_PASS) {
        vec2 p = dir.xz / max(dir.y + 0.22, 0.08);
        p = p * cloud_scale + vec2(TIME * cloud_speed, 0.0);
        float n = fbm(p);
        float cloud = smoothstep(cloud_coverage - cloud_softness, cloud_coverage + cloud_softness, n);
        float horizon_fade = smoothstep(-0.05, 0.16, dir.y);
        cloud *= horizon_fade;
        COLOR = cloud_color * cloud;
        ALPHA = cloud * 0.92;
    } else {
        float h = clamp(dir.y, 0.0, 1.0);
        vec3 base = mix(sky_horizon, sky_top, pow(h, 0.55));
        COLOR = base + HALF_RES_COLOR.rgb * HALF_RES_COLOR.a;
    }
}
