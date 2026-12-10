shader_type fog;

uniform vec3 fog_color : source_color = vec3(0.72, 0.68, 0.62);
uniform float base_density : hint_range(0.0, 2.0) = 0.12;
uniform float height_falloff : hint_range(0.0, 8.0) = 2.4;
uniform float noise_scale : hint_range(0.1, 20.0) = 3.0;
uniform float wind_speed : hint_range(0.0, 2.0) = 0.08;
uniform float noise_amount : hint_range(0.0, 1.0) = 0.35;

float hash(vec3 p) {
    return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453);
}

float noise3(vec3 p) {
    vec3 i = floor(p);
    vec3 f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    float a = mix(hash(i), hash(i + vec3(1,0,0)), f.x);
    float b = mix(hash(i + vec3(0,1,0)), hash(i + vec3(1,1,0)), f.x);
    float c = mix(hash(i + vec3(0,0,1)), hash(i + vec3(1,0,1)), f.x);
    float d = mix(hash(i + vec3(0,1,1)), hash(i + vec3(1,1,1)), f.x);
    return mix(mix(a, b, f.y), mix(c, d, f.y), f.z);
}

void fog() {
    vec3 p = WORLD_POSITION * noise_scale + vec3(TIME * wind_speed, 0.0, 0.0);
    float n = noise3(p);
    float height_mask = exp(-max(WORLD_POSITION.y, 0.0) * height_falloff);
    float density = base_density * height_mask * mix(1.0, n * 1.8, noise_amount);
    DENSITY = max(density, 0.0);
    ALBEDO = fog_color;
    EMISSION = fog_color * 0.015;
}
