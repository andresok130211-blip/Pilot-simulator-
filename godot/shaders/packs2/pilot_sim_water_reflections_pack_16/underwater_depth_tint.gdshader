shader_type spatial;
render_mode blend_mix, cull_back;

uniform vec4 near_water_color : source_color = vec4(0.16, 0.42, 0.43, 1.0);
uniform vec4 far_water_color : source_color = vec4(0.008, 0.045, 0.075, 1.0);
uniform float depth_fade_start = 2.0;
uniform float depth_fade_end = 35.0;
uniform float absorption_strength = 1.0;

void fragment() {
    float depth_factor = clamp((VERTEX.z * -1.0 - depth_fade_start) / max(depth_fade_end - depth_fade_start, 0.001), 0.0, 1.0);
    float absorption = 1.0 - exp(-depth_factor * absorption_strength * 3.0);
    ALBEDO = mix(near_water_color.rgb, far_water_color.rgb, absorption);
    ROUGHNESS = 0.28 + absorption * 0.22;
}
