shader_type particles;

uniform vec3 wind_velocity = vec3(1.0, 0.0, 0.15);
uniform float impact_speed = 12.0;
uniform float gravity = 9.8;
uniform float bounce = 0.35;

void start() {
    float seed = float(INDEX) * 9.31;
    VELOCITY = wind_velocity + vec3(sin(seed), 0.0, cos(seed)) * 1.2;
    VELOCITY.y = -impact_speed * (0.65 + fract(sin(seed * 2.0) * 43758.5) * 0.7);
    CUSTOM.x = 0.0;
}
void process() {
    VELOCITY.y -= gravity * DELTA;
    VELOCITY.xz += wind_velocity.xz * 0.08 * DELTA;
    TRANSFORM[3].xyz += VELOCITY * DELTA;
    if (TRANSFORM[3].y < 0.0) {
        TRANSFORM[3].y = 0.0;
        VELOCITY.y = abs(VELOCITY.y) * bounce;
        VELOCITY.xz *= 0.72;
        CUSTOM.x += 1.0;
    }
    if (CUSTOM.x > 3.0) {
        ACTIVE = false;
    }
}
