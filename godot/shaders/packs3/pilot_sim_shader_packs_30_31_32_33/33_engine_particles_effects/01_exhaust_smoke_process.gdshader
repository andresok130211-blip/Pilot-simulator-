shader_type particles;
uniform float upward_acceleration = 0.7;
uniform float turbulence = 0.35;
uniform float drag_factor = 0.985;
void start() {
    VELOCITY = vec3(0.0, 0.2, 0.0);
    CUSTOM = vec4(0.0, 0.0, 0.0, 0.0);
}
void process() {
    float seed = float(NUMBER) * 12.9898;
    vec3 drift = vec3(sin(TIME + seed), 0.0, cos(TIME * 0.7 + seed)) * turbulence;
    VELOCITY += (vec3(0.0, upward_acceleration, 0.0) + drift) * DELTA;
    VELOCITY *= drag_factor;
    TRANSFORM[3].xyz += VELOCITY * DELTA;
    float life = 1.0 - CUSTOM.x;
    CUSTOM.x += DELTA / max(LIFETIME, 0.01);
    COLOR.a = clamp(life, 0.0, 1.0);
}