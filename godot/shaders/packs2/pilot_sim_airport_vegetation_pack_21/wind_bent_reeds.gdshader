shader_type spatial;
render_mode cull_disabled;

uniform sampler2D reed_albedo : source_color;
uniform float wind_speed = 1.4;
uniform float wind_strength = 0.22;
uniform float alpha_cutoff = 0.35;
uniform vec4 reed_tint : source_color = vec4(0.92, 0.88, 0.68, 1.0);

void vertex() {
    float height_mask = clamp(UV.y, 0.0, 1.0);
    float phase = MODEL_MATRIX[3].x * 0.31 + MODEL_MATRIX[3].z * 0.27;
    float sway = sin(TIME * wind_speed + phase + VERTEX.y * 0.8);
    VERTEX.x += sway * wind_strength * height_mask * height_mask;
    VERTEX.z += cos(TIME * wind_speed * 0.76 + phase) * wind_strength * 0.35 * height_mask;
}

void fragment() {
    vec4 tex = texture(reed_albedo, UV) * reed_tint;
    ALBEDO = tex.rgb;
    ALPHA_SCISSOR_THRESHOLD = alpha_cutoff;
    ROUGHNESS = 0.9;
}
