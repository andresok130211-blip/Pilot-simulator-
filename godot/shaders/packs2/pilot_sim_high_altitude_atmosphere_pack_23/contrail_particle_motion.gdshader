shader_type particles;

uniform vec3 wind_velocity = vec3(1.2, 0.0, 0.25);
uniform float turbulence = 0.16;
uniform float spread = 0.12;
uniform float rise = 0.04;

void start() {
    float seed = float(INDEX) * 19.17;
    vec3 jitter = vec3(sin(seed), cos(seed * 1.7), sin(seed * 2.3));
    VELOCITY = wind_velocity + jitter * spread + vec3(0.0, rise, 0.0);
}
void process() {
    float seed = float(INDEX) * 0.23;
    vec3 gust = vec3(sin(TIME * 0.7 + seed), sin(TIME * 0.9 + seed * 1.3) * 0.4,
                     cos(TIME * 0.65 + seed));
    VELOCITY += gust * turbulence * DELTA;
    VELOCITY *= 1.0 - 0.025 * DELTA;
    TRANSFORM[3].xyz += VELOCITY * DELTA;
    COLOR.a = 1.0 - smoothstep(0.65, 1.0, CUSTOM.y);
}
