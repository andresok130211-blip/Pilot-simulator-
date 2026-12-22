shader_type spatial;

uniform sampler2D pavement_albedo : source_color;
uniform sampler2D snow_mask : hint_default_white;
uniform sampler2D slush_noise : hint_default_white;
uniform vec4 snow_color : source_color = vec4(0.82, 0.88, 0.94, 1.0);
uniform float snow_amount = 0.45;
uniform float slush_amount = 0.25;

void fragment() {
    vec3 pavement = texture(pavement_albedo, UV).rgb;
    float snow = clamp(texture(snow_mask, UV).r * snow_amount, 0.0, 1.0);
    float slush = texture(slush_noise, UV * 3.0).r * slush_amount * snow;
    vec3 wet_snow = mix(snow_color.rgb, pavement * 0.72, slush);
    ALBEDO = mix(pavement, wet_snow, snow);
    ROUGHNESS = mix(0.82, 0.34, slush);
    METALLIC = 0.0;
}
