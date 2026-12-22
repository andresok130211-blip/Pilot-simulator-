shader_type spatial;
uniform sampler2D base_tex : source_color, repeat_enable;
uniform sampler2D rubber_mask : hint_default_black, repeat_enable;
uniform sampler2D normal_tex : hint_normal, repeat_enable;
uniform float strength : hint_range(0.0,1.0)=0.8;
void fragment(){ float m=texture(rubber_mask,UV).r*strength; ALBEDO=mix(texture(base_tex,UV).rgb,vec3(0.045,0.04,0.035),m); NORMAL_MAP=texture(normal_tex,UV).rgb; ROUGHNESS=mix(0.78,0.95,m); }
