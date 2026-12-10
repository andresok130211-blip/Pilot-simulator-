shader_type particles;

uniform vec3 wind_direction = vec3(1.0, 0.0, 0.1);
uniform float wind_strength : hint_range(0.0, 12.0) = 3.5;
uniform float lift : hint_range(0.0, 3.0) = 0.25;
uniform float turbulence : hint_range(0.0, 4.0) = 1.0;

void start() {
    float seed = rand_from_seed(ivec2(NUMBER, RANDOM_SEED)).x;
    VELOCITY = normalize(wind_direction) * wind_strength + vec3(0.0, lift, 0.0);
    CUSTOM = vec4(seed, seed * 31.0, 0.0, 0.0);
}

void process() {
    float gust = sin(TIME * 0.8 + CUSTOM.y) * turbulence;
    VELOCITY.x += gust * DELTA;
    VELOCITY.y += cos(TIME * 1.3 + CUSTOM.x * 10.0) * turbulence * 0.08 * DELTA;
    TRANSFORM[3].xyz += VELOCITY * DELTA;
}
