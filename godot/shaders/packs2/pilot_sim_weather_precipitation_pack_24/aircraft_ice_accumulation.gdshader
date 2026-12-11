shader_type spatial;

uniform sampler2D base_albedo : source_color;
uniform sampler2D ice_mask : hint_default_white;
uniform sampler2D ice_normal : hint_normal;
uniform vec4 ice_color : source_color = vec4(0.72, 0.84, 0.94, 1.0);
uniform float ice_amount = 0.35;
uniform float ice_roughness = 0.28;
uniform float frost_noise_scale = 22.0;

void fragment() {
    vec3 base = texture(base_albedo, UV).rgb;
    float mask = texture(ice_mask, UV).r * ice_amount;
    float grain = 0.88 + 0.12 * sin(UV.x * frost_noise_scale * 13.0 + UV.y * 17.0);
    ALBEDO = mix(base, ice_color.rgb * grain, clamp(mask, 0.0, 1.0));
    NORMAL_MAP = mix(vec3(0.5, 0.5, 1.0), texture(ice_normal, UV).rgb, clamp(mask, 0.0, 1.0));
    ROUGHNESS = mix(0.78, ice_roughness, clamp(mask, 0.0, 1.0));
}
