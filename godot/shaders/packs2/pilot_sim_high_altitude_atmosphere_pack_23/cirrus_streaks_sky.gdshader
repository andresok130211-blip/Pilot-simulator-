shader_type sky;
render_mode use_half_res_pass;

uniform vec3 cirrus_color : source_color = vec3(0.84, 0.90, 0.98);
uniform float density = 0.28;
uniform float stretch = 7.0;
uniform float drift = 0.006;

float hash21(vec2 p) {
    return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}
float noise2(vec2 p) {
    vec2 i = floor(p), f = fract(p);
    f = f*f*(3.0-2.0*f);
    return mix(mix(hash21(i),hash21(i+vec2(1,0)),f.x),
               mix(hash21(i+vec2(0,1)),hash21(i+vec2(1,1)),f.x),f.y);
}
void sky() {
    if (AT_HALF_RES_PASS) {
        vec3 d = normalize(EYEDIR);
        float band = smoothstep(0.12, 0.35, d.y) * (1.0 - smoothstep(0.55, 0.72, d.y));
        vec2 p = d.xz / max(d.y, 0.12);
        p = vec2(p.x * stretch, p.y * 1.4) + vec2(TIME * drift, 0.0);
        float streak = noise2(p * 3.0) * 0.65 + noise2(p * 8.0) * 0.35;
        float wisps = smoothstep(0.58, 0.82, streak) * density * band;
        COLOR = cirrus_color;
        ALPHA = wisps * 0.55;
    } else {
        COLOR = vec3(0.0);
        ALPHA = 0.0;
    }
}
