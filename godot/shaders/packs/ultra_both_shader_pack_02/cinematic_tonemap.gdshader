shader_type canvas_item;
render_mode unshaded;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float exposure : hint_range(0.25, 3.0) = 1.0;
uniform float contrast : hint_range(0.5, 1.8) = 1.08;
uniform float saturation : hint_range(0.0, 1.6) = 1.04;
uniform float bloom_strength : hint_range(0.0, 2.0) = 0.28;
uniform float bloom_threshold : hint_range(0.5, 3.0) = 1.1;
uniform float vignette_strength : hint_range(0.0, 1.0) = 0.13;
uniform float vignette_radius : hint_range(0.2, 1.0) = 0.72;
uniform float chromatic_aberration : hint_range(0.0, 0.006) = 0.0008;

vec3 aces_fitted(vec3 x) {
    const float a=2.51, b=0.03, c=2.43, d=0.59, e=0.14;
    return clamp((x*(a*x+b))/(x*(c*x+d)+e),0.0,1.0);
}
void fragment() {
    vec2 uv = SCREEN_UV;
    vec2 dir = uv - vec2(0.5);
    float ca = chromatic_aberration * length(dir) * 2.0;
    vec3 source;
    source.r = texture(screen_tex, uv + dir * ca).r;
    source.g = texture(screen_tex, uv).g;
    source.b = texture(screen_tex, uv - dir * ca).b;

    vec2 px = SCREEN_PIXEL_SIZE * 2.0;
    vec3 bloom = vec3(0.0);
    float weights = 0.0;
    for (int x=-2; x<=2; x++) {
        for (int y=-2; y<=2; y++) {
            vec3 s = texture(screen_tex, uv + vec2(float(x),float(y))*px).rgb;
            vec3 bright = max(s - vec3(bloom_threshold), vec3(0.0));
            float w = 1.0 / (1.0 + float(x*x+y*y));
            bloom += bright * w;
            weights += w;
        }
    }
    vec3 color = (source + bloom / max(weights,0.001) * bloom_strength) * exposure;
    color = (color - 0.5) * contrast + 0.5;
    float gray = dot(color, vec3(0.2126,0.7152,0.0722));
    color = mix(vec3(gray), color, saturation);
    color = aces_fitted(max(color,vec3(0.0)));

    float vig = smoothstep(vignette_radius, vignette_radius + 0.42, length(dir) * 1.414);
    color *= 1.0 - vig * vignette_strength;
    COLOR = vec4(color,1.0);
}
