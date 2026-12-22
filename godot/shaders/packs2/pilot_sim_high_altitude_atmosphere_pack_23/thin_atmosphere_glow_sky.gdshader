shader_type sky;

uniform vec3 glow_color : source_color = vec3(0.30, 0.52, 0.78);
uniform float glow_strength = 0.18;
uniform float glow_power = 5.0;
uniform float upper_atmosphere_start = 0.48;

void sky() {
    vec3 d = normalize(EYEDIR);
    float rim = pow(clamp(1.0 - abs(d.y), 0.0, 1.0), glow_power);
    float upper = smoothstep(upper_atmosphere_start, 0.95, d.y);
    COLOR = glow_color * rim * glow_strength * (0.35 + upper);
}
