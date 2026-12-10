shader_type sky;

uniform vec3 zenith_color : source_color = vec3(0.055, 0.12, 0.28);
uniform vec3 horizon_color : source_color = vec3(0.95, 0.38, 0.16);
uniform vec3 sunset_band_color : source_color = vec3(1.0, 0.66, 0.34);
uniform vec3 sun_color : source_color = vec3(1.0, 0.78, 0.52);
uniform float sun_size : hint_range(0.001, 0.08) = 0.018;
uniform float horizon_falloff : hint_range(0.1, 8.0) = 1.8;
uniform float glow_strength : hint_range(0.0, 5.0) = 1.25;
uniform float exposure = 1.0;

void sky() {
    vec3 dir = normalize(EYEDIR);
    float h = clamp(dir.y * 0.5 + 0.5, 0.0, 1.0);
    float gradient = pow(h, horizon_falloff);
    vec3 sky_col = mix(horizon_color, zenith_color, gradient);
    float sunset = exp(-abs(dir.y + 0.035) * 22.0);
    sky_col = mix(sky_col, sunset_band_color, sunset * 0.52);

    vec3 sun_dir = normalize(LIGHT0_DIRECTION);
    float sun_dot = max(dot(dir, -sun_dir), 0.0);
    float disk = smoothstep(1.0 - sun_size, 1.0 - sun_size * 0.45, sun_dot);
    float halo = pow(sun_dot, 18.0) * glow_strength;
    sky_col += sun_color * (disk * 4.0 + halo);

    float aerial = smoothstep(-0.08, 0.12, dir.y);
    COLOR = sky_col * exposure * mix(0.88, 1.0, aerial);
}
