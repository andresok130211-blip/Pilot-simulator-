shader_type particles;
uniform float wind_strength = 0.8;
uniform vec3 wind_direction = vec3(1.0, 0.0, 0.25);
uniform float lift = 0.35;
uniform float turbulence = 0.45;

void start() {
    float seed = float(INDEX) * 17.13;
    VELOCITY = vec3(
        sin(seed) * 0.7,
        lift + fract(sin(seed * 2.7) * 43758.5) * 0.45,
        cos(seed * 1.3) * 0.7
    );
    VELOCITY += normalize(wind_direction) * wind_strength;
}

void process() {
    float seed = float(INDEX) * 0.17;
    vec3 gust = vec3(
        sin(TIME * 1.7 + seed),
        cos(TIME * 1.2 + seed * 2.0) * 0.25,
        cos(TIME * 1.4 + seed)
    ) * turbulence;
    VELOCITY += gust * DELTA;
    VELOCITY.y -= 0.12 * DELTA;
    TRANSFORM[3].xyz += VELOCITY * DELTA;
    float life = CUSTOM.y;
    COLOR.a = 1.0 - smoothstep(0.55, 1.0, life);
}
