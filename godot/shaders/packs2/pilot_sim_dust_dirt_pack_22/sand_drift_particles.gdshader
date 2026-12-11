shader_type particles;
uniform vec3 wind_direction = vec3(1.0, 0.0, 0.2);
uniform float wind_speed = 1.5;
uniform float vertical_flutter = 0.12;

void start() {
    float seed = float(INDEX) * 7.77;
    VELOCITY = normalize(wind_direction) * wind_speed;
    VELOCITY.y += sin(seed) * vertical_flutter;
    VELOCITY.x += cos(seed * 1.3) * 0.25;
}

void process() {
    float seed = float(INDEX) * 0.13;
    VELOCITY.y += sin(TIME * 3.0 + seed) * vertical_flutter * DELTA;
    VELOCITY *= 1.0 - 0.08 * DELTA;
    TRANSFORM[3].xyz += VELOCITY * DELTA;
    COLOR.a = 1.0 - smoothstep(0.65, 1.0, CUSTOM.y);
}
