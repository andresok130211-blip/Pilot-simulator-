shader_type particles;

uniform vec3 wind_velocity = vec3(0.8, 0.0, 0.2);
uniform float fall_speed = 2.4;
uniform float drift_strength = 0.8;
uniform float flutter = 0.65;

void start() {
    float seed = float(INDEX) * 11.73;
    VELOCITY = wind_velocity + vec3(sin(seed), 0.0, cos(seed * 1.7)) * drift_strength;
    VELOCITY.y = -fall_speed * (0.55 + fract(sin(seed) * 43758.5) * 0.9);
    CUSTOM.x = seed;
}
void process() {
    float seed = CUSTOM.x;
    VELOCITY.x += sin(TIME * 1.2 + seed) * flutter * DELTA;
    VELOCITY.z += cos(TIME * 0.9 + seed * 1.3) * flutter * DELTA;
    VELOCITY.y = min(VELOCITY.y, -0.3);
    TRANSFORM[3].xyz += VELOCITY * DELTA;
}
