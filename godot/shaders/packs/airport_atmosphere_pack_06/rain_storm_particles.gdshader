shader_type particles;

uniform vec3 wind_direction = vec3(1.0, 0.0, 0.18);
uniform float wind_strength : hint_range(0.0, 30.0) = 4.0;
uniform float fall_speed : hint_range(1.0, 50.0) = 22.0;
uniform float turbulence : hint_range(0.0, 5.0) = 0.8;

void start() {
    VELOCITY = normalize(wind_direction) * wind_strength + vec3(0.0, -fall_speed, 0.0);
    float seed = float(RANDOM_SEED % 1000u) / 1000.0 + float(NUMBER % 97u) * 0.01;
    TRANSFORM[3].xyz += vec3(seed - 0.5, 0.0, fract(seed * 13.7) - 0.5) * 2.0;
    CUSTOM.x = seed;
}

void process() {
    float gust = sin(TIME * 1.7 + CUSTOM.x * 19.0) * turbulence;
    VELOCITY.x += gust * DELTA;
    VELOCITY.z += cos(TIME + CUSTOM.x * 11.0) * turbulence * DELTA;
    TRANSFORM[3].xyz += VELOCITY * DELTA;
}
