shader_type particles;
uniform float kick_strength = 2.2;
uniform float spread = 1.0;
uniform vec3 local_direction = vec3(0.0, 0.35, -1.0);

void start() {
    float s = float(INDEX) * 12.9898;
    vec3 jitter = vec3(sin(s), fract(sin(s * 2.0) * 43758.5) - 0.5, cos(s * 1.7));
    VELOCITY = normalize(local_direction + jitter * spread) * kick_strength;
    CUSTOM.x = fract(sin(s * 3.1) * 43758.5);
}

void process() {
    VELOCITY.y -= 2.8 * DELTA;
    VELOCITY *= 1.0 - 0.35 * DELTA;
    TRANSFORM[3].xyz += VELOCITY * DELTA;
    COLOR.a = 1.0 - smoothstep(0.35, 1.0, CUSTOM.y);
}
