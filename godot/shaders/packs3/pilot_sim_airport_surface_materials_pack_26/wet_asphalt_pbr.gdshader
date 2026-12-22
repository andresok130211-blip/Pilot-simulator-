shader_type spatial;
uniform sampler2D albedo_tex : source_color, repeat_enable;
uniform sampler2D normal_tex : hint_normal, repeat_enable;
uniform sampler2D roughness_tex : hint_default_white, repeat_enable;
uniform sampler2D wet_mask : hint_default_black, repeat_enable;
uniform float wetness : hint_range(0.0,1.0)=0.8;
void fragment(){ vec2 u=UV; float w=texture(wet_mask,u).r*wetness; ALBEDO=texture(albedo_tex,u).rgb; NORMAL_MAP=texture(normal_tex,u).rgb; ROUGHNESS=mix(texture(roughness_tex,u).r,0.12,w); METALLIC=0.0; }
