shader_type particles;

uniform vec3 wind_direction = vec3(1.0, 0.0, 0.25);
uniform float wind_strength : hint_range(0.0, 8.0) = 1.2;
uniform float fall_speed : hint_range(0.1, 8.0) = 1.4;
uniform float flutter : hint_range(0.0, 3.0) = 0.75;

void start() {
    float seed = rand_from_seed(ivec2(NUMBER, RANDOM_SEED)).x;
    VELOCITY = normalize(wind_direction) * wind_strength + vec3(0.0, -fall_speed, 0.0);
    CUSTOM = vec4(seed, seed * 17.0, 0.0, 0.0);
}

void process() {
    float sway = sin(TIME * 1.4 + CUSTOM.y) * flutter;
    VELOCITY.x = normalize(wind_direction).x * wind_strength + sway;
    VELOCITY.z = normalize(wind_direction).z * wind_strength + cos(TIME + CUSTOM.y) * flutter;
    TRANSFORM[3].xyz += VELOCITY * DELTA;
}
