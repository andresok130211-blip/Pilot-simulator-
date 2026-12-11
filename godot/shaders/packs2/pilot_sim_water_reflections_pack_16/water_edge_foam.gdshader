shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

uniform vec4 foam_color : source_color = vec4(0.78, 0.86, 0.85, 1.0);
uniform sampler2D foam_noise;
uniform float foam_amount : hint_range(0.0, 1.0) = 0.35;
uniform float foam_speed = 0.08;
uniform float foam_cutoff : hint_range(0.0, 1.0) = 0.62;
uniform float roughness_value : hint_range(0.0, 1.0) = 0.82;

void fragment() {
    vec2 flow_uv = UV * 5.0 + vec2(TIME * foam_speed, -TIME * foam_speed * 0.43);
    float noise_value = texture(foam_noise, flow_uv).r;
    float shoreline = smoothstep(0.0, 0.18, UV.y) * (1.0 - smoothstep(0.72, 1.0, UV.y));
    float foam = smoothstep(foam_cutoff, foam_cutoff + 0.12, noise_value + shoreline * foam_amount);
    ALBEDO = mix(vec3(0.025, 0.12, 0.15), foam_color.rgb, foam);
    ROUGHNESS = mix(0.16, roughness_value, foam);
}
