shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

uniform sampler2D scratch_noise;
uniform sampler2D base_albedo : source_color;
uniform vec4 paint_color : source_color = vec4(0.76, 0.79, 0.82, 1.0);
uniform vec4 exposed_metal : source_color = vec4(0.42, 0.46, 0.49, 1.0);
uniform float scratch_scale = 38.0;
uniform float scratch_threshold : hint_range(0.0, 1.0) = 0.78;
uniform float scratch_amount : hint_range(0.0, 1.0) = 0.28;

void fragment() {
    vec2 uv = UV * vec2(scratch_scale * 2.2, scratch_scale);
    float noise_value = texture(scratch_noise, uv).r;
    float scratch = smoothstep(scratch_threshold, scratch_threshold + 0.08, noise_value) * scratch_amount;
    vec3 base = texture(base_albedo, UV).rgb * paint_color.rgb;
    ALBEDO = mix(base, exposed_metal.rgb, scratch);
    ROUGHNESS = mix(0.3, 0.68, scratch);
    METALLIC = mix(0.22, 0.82, scratch);
}
