shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled;

uniform sampler2D scene_color : hint_screen_texture, repeat_disable, filter_linear;
uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;
uniform float ao_strength : hint_range(0.0, 2.0) = 0.75;
uniform float radius_pixels : hint_range(1.0, 8.0) = 4.0;
uniform float depth_bias : hint_range(0.001, 0.2) = 0.025;
uniform float distance_fade : hint_range(1.0, 100.0) = 45.0;

float linear_depth(vec2 uv) {
    float d = textureLod(scene_depth, uv, 0.0).r;
    vec4 v = INV_PROJECTION_MATRIX * vec4(uv * 2.0 - 1.0, d, 1.0);
    return -v.z / max(v.w, 0.00001);
}

void fragment() {
    vec2 uv = SCREEN_UV;
    vec3 color = textureLod(scene_color, uv, 0.0).rgb;
    float center = linear_depth(uv);
    if (center > distance_fade || textureLod(scene_depth, uv, 0.0).r >= 0.99999) {
        ALBEDO = color;
        return;
    }

    vec2 texel = radius_pixels / VIEWPORT_SIZE;
    float occ = 0.0;
    float samples = 0.0;
    vec2 dirs[8] = vec2[](
        vec2(1.0, 0.0), vec2(-1.0, 0.0),
        vec2(0.0, 1.0), vec2(0.0, -1.0),
        vec2(0.707, 0.707), vec2(-0.707, 0.707),
        vec2(0.707, -0.707), vec2(-0.707, -0.707)
    );

    for (int i = 0; i < 8; i++) {
        vec2 suv = clamp(uv + dirs[i] * texel, vec2(0.001), vec2(0.999));
        float neighbor = linear_depth(suv);
        float delta = center - neighbor;
        occ += step(depth_bias, delta) * smoothstep(0.0, 0.35, delta);
        samples += 1.0;
    }

    float ao = clamp(1.0 - (occ / samples) * ao_strength, 0.35, 1.0);
    ao = mix(ao, 1.0, smoothstep(distance_fade * 0.65, distance_fade, center));
    ALBEDO = color * ao;
}
