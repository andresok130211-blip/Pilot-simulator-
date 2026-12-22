shader_type particles;
uniform vec3 blast_direction = vec3(0.0, 0.08, -1.0);
uniform float blast_speed = 5.0;
uniform float spread = 0.7;
uniform float turbulence = 1.2;

void start() {
    float seed = float(INDEX) * 23.71;
    vec3 rnd = vec3(sin(seed), cos(seed * 1.4), sin(seed * 2.1));
    VELOCITY = normalize(blast_direction + rnd * spread) * blast_speed;
    VELOCITY.y = abs(VELOCITY.y) * 0.45 + 0.15;
}

void process() {
    float seed = float(INDEX) * 0.31;
    VELOCITY += vec3(
        sin(TIME * 2.0 + seed),
        cos(TIME * 1.6 + seed) * 0.3,
        cos(TIME * 1.8 + seed)
    ) * turbulence * DELTA;
    VELOCITY.y -= 0.65 * DELTA;
    TRANSFORM[3].xyz += VELOCITY * DELTA;
    COLOR.a = 1.0 - smoothstep(0.5, 1.0, CUSTOM.y);
}
