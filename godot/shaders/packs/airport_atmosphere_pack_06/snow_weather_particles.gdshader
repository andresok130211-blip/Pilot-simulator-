shader_type particles;

uniform vec3 wind_direction = vec3(1.0, 0.0, 0.25);
uniform float wind_strength : hint_range(0.0, 8.0) = 1.2;
uniform float fall_speed : hint_range(0.1, 8.0) = 1.4;
uniform float flutter : hint_range(0.0, 3.0) = 0.75;

void start() {
    float seed = float(RANDOM_SEED % 1000u) / 1000.0 + float(NUMBER % 97u) * 0.01;
    VELOCITY = normalize(wind_direction) * wind_strength + vec3(0.0, -fall_speed, 0.0);
    uint s = RANDOM_SEED + uint(NUMBER) * 747796405u; s = (s ^ (s >> 16u)) * 2246822519u; uint s2 = (s ^ (s >> 13u)) * 3266489917u; uint s3 = (s2 ^ (s2 >> 16u)) * 668265263u;
    TRANSFORM[3].xyz += vec3(float(s & 65535u) / 65535.0 - 0.5, float(s2 & 65535u) / 65535.0 * 12.0 - 12.0 * 0.5, float(s3 & 65535u) / 65535.0 - 0.5) * vec3(70.0, 1.0, 70.0);
    CUSTOM = vec4(seed, seed * 17.0, 0.0, 0.0);
}

void process() {
    float sway = sin(TIME * 1.4 + CUSTOM.y) * flutter;
    VELOCITY.x = normalize(wind_direction).x * wind_strength + sway;
    VELOCITY.z = normalize(wind_direction).z * wind_strength + cos(TIME + CUSTOM.y) * flutter;
    TRANSFORM[3].xyz += VELOCITY * DELTA;
}
