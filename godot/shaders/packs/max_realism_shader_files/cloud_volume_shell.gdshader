shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never;

uniform vec3 cloud_color : source_color = vec3(0.94, 0.96, 1.0);
uniform vec3 shadow_color : source_color = vec3(0.43, 0.49, 0.60);
uniform float coverage : hint_range(0.0, 1.0) = 0.54;
uniform float scale = 0.00022;
uniform float detail = 3.2;
uniform float time_scale = 0.0015;
uniform float opacity : hint_range(0.0, 1.0) = 0.92;
uniform vec2 wind = vec2(1.0, 0.25);
varying vec3 world_pos;

float hash21(vec2 p) {
    p = fract(p * vec2(123.34, 456.21));
    p += dot(p, p + 45.32);
    return fract(p.x * p.y);
}
float noise2(vec2 p) {
    vec2 i = floor(p), f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash21(i), hash21(i+vec2(1.0,0.0)), f.x),
               mix(hash21(i+vec2(0.0,1.0)), hash21(i+vec2(1.0,1.0)), f.x), f.y);
}
float fbm(vec2 p) {
    float v = 0.0, a = 0.5;
    for (int i=0; i<5; i++) {
        v += noise2(p) * a;
        p = p * 2.03 + 7.1;
        a *= 0.5;
    }
    return v;
}
void vertex() {
    world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
    vec2 p = world_pos.xz * scale + wind * TIME * time_scale;
    float broad = fbm(p);
    float fine = fbm(p * detail + 13.7);
    float density = broad * 0.78 + fine * 0.22;
    float alpha = smoothstep(coverage - 0.12, coverage + 0.12, density);
    float underside = smoothstep(0.35, 0.78, fine) * 0.28;
    vec3 c = mix(shadow_color, cloud_color, clamp(0.68 + underside, 0.0, 1.0));
    ALBEDO = c;
    ALPHA = alpha * opacity;
}
