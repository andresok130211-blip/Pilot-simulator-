shader_type particles;

uniform vec3 wind_direction = vec3(1.0, 0.0, 0.1);
uniform float wind_strength : hint_range(0.0, 12.0) = 3.5;
uniform float lift : hint_range(0.0, 3.0) = 0.25;
uniform float turbulence : hint_range(0.0, 4.0) = 1.0;

void start() {
    float seed = float(RANDOM_SEED % 1000u) / 1000.0 + float(NUMBER % 97u) * 0.01;
    VELOCITY = normalize(wind_direction) * wind_strength + vec3(0.0, lift, 0.0);
    uint s = RANDOM_SEED + uint(NUMBER) * 747796405u; s = (s ^ (s >> 16u)) * 2246822519u; uint s2 = (s ^ (s >> 13u)) * 3266489917u; uint s3 = (s2 ^ (s2 >> 16u)) * 668265263u;
    TRANSFORM[3].xyz += vec3(float(s & 65535u) / 65535.0 - 0.5, float(s2 & 65535u) / 65535.0 * 4.0 - 4.0 * 0.5, float(s3 & 65535u) / 65535.0 - 0.5) * vec3(70.0, 1.0, 70.0);
    CUSTOM = vec4(seed, seed * 31.0, 0.0, 0.0);
}

void process() {
    float gust = sin(TIME * 0.8 + CUSTOM.y) * turbulence;
    VELOCITY.x += gust * DELTA;
    VELOCITY.y += cos(TIME * 1.3 + CUSTOM.x * 10.0) * turbulence * 0.08 * DELTA;
    TRANSFORM[3].xyz += VELOCITY * DELTA;
}
