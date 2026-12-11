shader_type sky;
render_mode use_half_res_pass;

uniform vec3 cloud_tint : source_color = vec3(0.88, 0.92, 0.98);
uniform float cloud_coverage = 0.48;
uniform float cloud_scale = 3.8;
uniform float cloud_speed = 0.012;
uniform float cloud_softness = 0.16;
uniform float cloud_altitude = 0.12;

float hash21(vec2 p) {
    p = fract(p * vec2(123.34, 456.21));
    p += dot(p, p + 45.32);
    return fract(p.x * p.y);
}
float noise2(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash21(i), hash21(i + vec2(1.0,0.0)), f.x),
               mix(hash21(i + vec2(0.0,1.0)), hash21(i + vec2(1.0,1.0)), f.x), f.y);
}
float fbm(vec2 p) {
    float v = 0.0;
    float a = 0.5;
    for (int i = 0; i < 4; i++) {
        v += noise2(p) * a;
        p *= 2.03;
        a *= 0.5;
    }
    return v;
}
void sky() {
    if (AT_HALF_RES_PASS) {
        vec3 d = normalize(EYEDIR);
        float band = smoothstep(cloud_altitude - 0.18, cloud_altitude + 0.08, d.y) *
                     (1.0 - smoothstep(cloud_altitude + 0.48, cloud_altitude + 0.72, d.y));
        vec2 p = d.xz / max(d.y + 0.42, 0.18) * cloud_scale;
        p += vec2(TIME * cloud_speed, TIME * cloud_speed * 0.31);
        float n = fbm(p) * 0.72 + fbm(p * 2.7 + 8.1) * 0.28;
        float density = smoothstep(cloud_coverage - cloud_softness, cloud_coverage + cloud_softness, n);
        float alpha = density * band * 0.82;
        COLOR = cloud_tint;
        ALPHA = alpha;
    } else {
        COLOR = vec3(0.0);
        ALPHA = 0.0;
    }
}
