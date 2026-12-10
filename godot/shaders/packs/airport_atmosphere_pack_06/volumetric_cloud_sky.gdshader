shader_type sky;
render_mode use_half_res_pass;

uniform vec3 cloud_color : source_color = vec3(0.92, 0.82, 0.72);
uniform vec3 shadow_color : source_color = vec3(0.28, 0.32, 0.42);
uniform float cloud_coverage : hint_range(0.0, 1.0) = 0.48;
uniform float cloud_density : hint_range(0.2, 3.0) = 1.15;
uniform float cloud_scale : hint_range(1.0, 80.0) = 18.0;
uniform float cloud_speed : hint_range(0.0, 2.0) = 0.035;
uniform float cloud_height : hint_range(-0.2, 0.8) = 0.12;
uniform float cloud_softness : hint_range(0.01, 0.5) = 0.16;

float hash31(vec3 p) {
    p = fract(p * 0.1031);
    p += dot(p, p.yzx + 33.33);
    return fract((p.x + p.y) * p.z);
}

float noise3(vec3 x) {
    vec3 i = floor(x);
    vec3 f = fract(x);
    f = f * f * (3.0 - 2.0 * f);
    float n000 = hash31(i + vec3(0,0,0));
    float n100 = hash31(i + vec3(1,0,0));
    float n010 = hash31(i + vec3(0,1,0));
    float n110 = hash31(i + vec3(1,1,0));
    float n001 = hash31(i + vec3(0,0,1));
    float n101 = hash31(i + vec3(1,0,1));
    float n011 = hash31(i + vec3(0,1,1));
    float n111 = hash31(i + vec3(1,1,1));
    float a = mix(mix(n000, n100, f.x), mix(n010, n110, f.x), f.y);
    float b = mix(mix(n001, n101, f.x), mix(n011, n111, f.x), f.y);
    return mix(a, b, f.z);
}

float fbm(vec3 p) {
    float v = 0.0;
    float a = 0.5;
    for (int i = 0; i < 5; i++) {
        v += noise3(p) * a;
        p = p * 2.03 + vec3(13.1, 7.7, 3.4);
        a *= 0.5;
    }
    return v;
}

void sky() {
    if (AT_HALF_RES_PASS) {
        vec3 d = normalize(EYEDIR);
        float layer = smoothstep(cloud_height - cloud_softness, cloud_height + cloud_softness, d.y);
        vec3 p = d * cloud_scale + vec3(TIME * cloud_speed, 0.0, TIME * cloud_speed * 0.42);
        float n = fbm(p);
        float shape = smoothstep(cloud_coverage, cloud_coverage + cloud_softness, n * cloud_density);
        float cloud = shape * (1.0 - layer);
        float light = clamp(dot(d, normalize(-LIGHT0_DIRECTION)) * 0.5 + 0.5, 0.0, 1.0);
        vec3 c = mix(shadow_color, cloud_color, 0.35 + light * 0.65);
        COLOR = c;
        ALPHA = cloud * 0.88;
    } else {
        COLOR = vec3(0.0);
        ALPHA = 0.0;
    }
}
