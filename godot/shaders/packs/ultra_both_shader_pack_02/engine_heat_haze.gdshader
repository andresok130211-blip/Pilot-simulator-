shader_type canvas_item;
render_mode unshaded, blend_mix;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform sampler2D heat_mask : hint_default_white, filter_linear_mipmap;
uniform float distortion : hint_range(0.0, 0.035) = 0.008;
uniform float heat_speed : hint_range(0.0, 8.0) = 2.4;
uniform float heat_scale : hint_range(2.0, 80.0) = 24.0;
uniform float shimmer : hint_range(0.0, 1.0) = 0.55;
uniform float vertical_flow = 1.0;

float hash21(vec2 p) {
    p = fract(p * vec2(123.34,456.21));
    p += dot(p,p+45.32);
    return fract(p.x*p.y);
}
float noise2(vec2 p) {
    vec2 i=floor(p), f=fract(p); f=f*f*(3.0-2.0*f);
    return mix(mix(hash21(i),hash21(i+vec2(1.0,0.0)),f.x),
               mix(hash21(i+vec2(0.0,1.0)),hash21(i+vec2(1.0,1.0)),f.x),f.y);
}
void fragment() {
    vec2 uv = SCREEN_UV;
    float mask = texture(heat_mask, uv).r;
    vec2 p = uv * heat_scale + vec2(0.0, -TIME * heat_speed * vertical_flow);
    float n1 = noise2(p);
    float n2 = noise2(p * 2.17 + 13.4);
    vec2 offset = vec2(n1-0.5, n2-0.5) * distortion * shimmer * mask;
    vec3 col = texture(screen_tex, clamp(uv + offset, vec2(0.001), vec2(0.999))).rgb;
    COLOR = vec4(col, mask * 0.85);
}
