shader_type spatial;
render_mode cull_disabled;

uniform vec4 grass_color : source_color = vec4(0.22, 0.38, 0.12, 1.0);
uniform float wind_speed = 1.2;
uniform float wind_strength = 0.16;
uniform float blade_height = 1.0;
uniform float gust_scale = 0.35;

void vertex() {
    float h = clamp(UV.y, 0.0, 1.0);
    float phase = dot(MODEL_MATRIX[3].xyz, vec3(0.17, 0.11, 0.13));
    float gust = sin(TIME * wind_speed + VERTEX.x * 0.7 + phase);
    float detail = sin(TIME * wind_speed * 1.73 + VERTEX.z * 1.9 + phase * 2.0);
    VERTEX.x += h * h * wind_strength * (gust + detail * gust_scale);
    VERTEX.z += h * h * wind_strength * 0.55 * sin(TIME * wind_speed * 0.83 + phase);
}

void fragment() {
    float variation = 0.88 + 0.12 * sin(UV.x * 37.0 + UV.y * 19.0);
    ALBEDO = grass_color.rgb * variation;
    ROUGHNESS = 0.92;
}
