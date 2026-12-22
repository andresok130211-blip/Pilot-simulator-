shader_type spatial;
render_mode cull_back;

uniform vec4 housing_color : source_color = vec4(0.12, 0.13, 0.15, 1.0);
uniform vec4 lamp_color : source_color = vec4(1.0, 0.86, 0.68, 1.0);
uniform float lamp_emission : hint_range(0.0, 50.0) = 14.0;
uniform float lamp_mask_threshold : hint_range(0.0, 1.0) = 0.82;

void fragment() {
    float lamp_mask = smoothstep(lamp_mask_threshold, 1.0, COLOR.r);
    ALBEDO = mix(housing_color.rgb, lamp_color.rgb, lamp_mask);
    ROUGHNESS = mix(0.78, 0.24, lamp_mask);
    METALLIC = 0.25;
    EMISSION = lamp_color.rgb * lamp_emission * lamp_mask;
}
