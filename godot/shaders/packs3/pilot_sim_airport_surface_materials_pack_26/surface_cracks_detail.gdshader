shader_type spatial;
uniform sampler2D base_tex : source_color, repeat_enable;
uniform sampler2D crack_mask : hint_default_black, repeat_enable;
uniform sampler2D normal_tex : hint_normal, repeat_enable;
uniform vec4 crack_color : source_color=vec4(0.12,0.11,0.10,1.0);
uniform float strength : hint_range(0.0,1.0)=0.8;
void fragment(){ float c=texture(crack_mask,UV).r*strength; ALBEDO=mix(texture(base_tex,UV).rgb,crack_color.rgb,c); NORMAL_MAP=texture(normal_tex,UV).rgb; ROUGHNESS=mix(0.72,0.98,c); }
