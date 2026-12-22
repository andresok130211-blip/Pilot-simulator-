shader_type particles;

uniform vec3 wind_velocity = vec3(1.8, 0.0, 0.35);
uniform float fall_speed = 18.0;
uniform float wind_turbulence = 0.35;
uniform float spread = 2.0;

void start() {
    float seed = float(INDEX) * 17.17;
    vec3 jitter = vec3(sin(seed), 0.0, cos(seed * 1.31)) * spread;
    VELOCITY = wind_velocity + jitter + vec3(0.0, -fall_speed, 0.0);
    COLOR.a = 0.65 + fract(sin(seed * 2.1) * 43758.5) * 0.35;
}
void process() {
    float seed = float(INDEX) * 0.19;
    VELOCITY.x += sin(TIME * 1.7 + seed) * wind_turbulence * DELTA;
    VELOCITY.z += cos(TIME * 1.3 + seed) * wind_turbulence * DELTA;
    VELOCITY.y = -fall_speed;
    TRANSFORM[3].xyz += VELOCITY * DELTA;
}
