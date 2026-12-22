shader_type spatial;
uniform sampler2D base_tex : source_color, repeat_enable;
uniform sampler2D stain_mask : hint_default_black, repeat_enable;
uniform sampler2D normal_tex : hint_normal, repeat_enable;
uniform float strength : hint_range(0.0,1.0)=0.65;
void fragment(){ float s=texture(stain_mask,UV).r*strength; ALBEDO=mix(texture(base_tex,UV).rgb,vec3(0.12,0.105,0.085),s); NORMAL_MAP=texture(normal_tex,UV).rgb; ROUGHNESS=mix(0.85,0.25,s); }
