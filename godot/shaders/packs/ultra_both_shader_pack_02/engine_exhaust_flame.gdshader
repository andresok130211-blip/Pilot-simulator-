shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_opaque;

uniform vec4 flame_color : source_color = vec4(1.0, 0.34, 0.07, 1.0);
uniform vec4 hot_core_color : source_color = vec4(1.0, 0.88, 0.58, 1.0);
uniform float intensity : hint_range(0.0, 30.0) = 5.0;
uniform float animation_speed = 3.0;
uniform float turbulence : hint_range(0.0, 2.0) = 0.6;
uniform float opacity : hint_range(0.0, 1.0) = 0.75;

float hash21(vec2 p) {
    p=fract(p*vec2(123.34,456.21)); p+=dot(p,p+45.32); return fract(p.x*p.y);
}
float noise2(vec2 p) {
    vec2 i=floor(p),f=fract(p); f=f*f*(3.0-2.0*f);
    return mix(mix(hash21(i),hash21(i+vec2(1.0,0.0)),f.x),
               mix(hash21(i+vec2(0.0,1.0)),hash21(i+vec2(1.0,1.0)),f.x),f.y);
}
void fragment() {
    vec2 uv = UV;
    float flow = TIME * animation_speed;
    float n = noise2(vec2(uv.x * 7.0, uv.y * 18.0 - flow));
    float width = mix(0.42, 0.12, uv.y) + (n - 0.5) * turbulence * 0.2;
    float shape = 1.0 - smoothstep(width, width + 0.12, abs(uv.x - 0.5));
    float tail = 1.0 - smoothstep(0.0, 1.0, uv.y);
    float core = 1.0 - smoothstep(0.02, 0.22, abs(uv.x - 0.5));
    vec3 col = mix(flame_color.rgb, hot_core_color.rgb, core * (1.0 - uv.y));
    float flicker = 0.88 + 0.12 * sin(TIME * 19.0 + n * 12.0);
    float a = shape * tail * flicker * opacity;
    ALBEDO = vec3(0.0);
    EMISSION = col * a * intensity;
    ALPHA = a;
}
