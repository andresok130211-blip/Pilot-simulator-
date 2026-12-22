shader_type sky;

uniform vec3 zenith_color : source_color = vec3(0.035, 0.16, 0.38);
uniform vec3 horizon_color : source_color = vec3(0.62, 0.76, 0.88);
uniform vec3 sun_color : source_color = vec3(1.0, 0.78, 0.52);
uniform vec3 sun_direction = vec3(0.2, 0.75, -0.4);
uniform float horizon_falloff = 2.4;
uniform float sun_power = 420.0;
uniform float sun_size = 0.018;
uniform float haze_strength = 0.22;

void sky() {
    vec3 dir = normalize(EYEDIR);
    float h = clamp(dir.y * 0.5 + 0.5, 0.0, 1.0);
    float gradient = pow(clamp(dir.y * 0.5 + 0.5, 0.0, 1.0), horizon_falloff);
    vec3 sky_col = mix(horizon_color, zenith_color, gradient);
    float horizon_haze = pow(1.0 - abs(dir.y), 5.0) * haze_strength;
    sky_col = mix(sky_col, horizon_color, horizon_haze);
    float sun_dot = max(dot(dir, normalize(sun_direction)), 0.0);
    float disc = smoothstep(1.0 - sun_size, 1.0, sun_dot);
    float glow = pow(sun_dot, 48.0) * 0.45 + pow(sun_dot, 8.0) * 0.08;
    COLOR = sky_col + sun_color * (disc * 2.2 + glow);
}
