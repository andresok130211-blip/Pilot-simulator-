shader_type sky;

uniform vec3 zenith_color : source_color = vec3(0.035, 0.22, 0.48);
uniform vec3 horizon_color : source_color = vec3(0.58, 0.76, 0.91);
uniform vec3 ground_color : source_color = vec3(0.12, 0.14, 0.16);
uniform vec3 sun_color : source_color = vec3(1.0, 0.82, 0.58);
uniform float sun_size : hint_range(0.001, 0.08) = 0.012;
uniform float horizon_power : hint_range(0.2, 8.0) = 1.8;
uniform float atmosphere_strength : hint_range(0.0, 3.0) = 1.0;

void sky() {
    vec3 dir = normalize(EYEDIR);
    float h = clamp(dir.y * 0.5 + 0.5, 0.0, 1.0);
    float sky_mix = pow(clamp(dir.y, 0.0, 1.0), 1.0 / horizon_power);
    vec3 col = mix(horizon_color, zenith_color, sky_mix);
    float below = smoothstep(0.0, -0.08, dir.y);
    col = mix(col, ground_color, below);
    if (LIGHT0_ENABLED) {
        float sun = pow(max(dot(dir, normalize(LIGHT0_DIRECTION)), 0.0), 1.0 / sun_size);
        col += sun_color * sun * LIGHT0_ENERGY * atmosphere_strength;
    }
    COLOR = col;
}
