shader_type canvas_item;
render_mode unshaded;

uniform sampler2D SCREEN_TEXTURE : hint_screen_texture, filter_linear_mipmap;
uniform float exposure : hint_range(0.5, 2.0) = 1.0;
uniform float contrast : hint_range(0.5, 1.5) = 1.04;
uniform float saturation : hint_range(0.0, 1.5) = 1.03;
uniform float vignette : hint_range(0.0, 1.0) = 0.12;
uniform float vignette_radius : hint_range(0.2, 1.2) = 0.78;
uniform float bloom_amount : hint_range(0.0, 1.0) = 0.12;
uniform float bloom_threshold : hint_range(0.5, 2.0) = 1.0;

void fragment() {
    vec2 uv = SCREEN_UV;
    vec3 color = texture(SCREEN_TEXTURE, uv).rgb * exposure;

    float lum = dot(color, vec3(0.2126, 0.7152, 0.0722));
    vec3 bright = max(color - vec3(bloom_threshold), vec3(0.0));
    color += bright * bloom_amount;

    color = (color - 0.5) * contrast + 0.5;
    float gray = dot(color, vec3(0.2126, 0.7152, 0.0722));
    color = mix(vec3(gray), color, saturation);

    vec2 centered = (uv - 0.5) * vec2(1.0, 1.0);
    float vig = smoothstep(vignette_radius, vignette_radius + 0.45, length(centered));
    color *= 1.0 - vig * vignette;
    COLOR = vec4(max(color, vec3(0.0)), 1.0);
}
