shader_type spatial;
uniform sampler2D pavement_tex : source_color, repeat_enable;
uniform sampler2D paint_mask : hint_default_black, repeat_enable;
uniform vec4 paint_color : source_color=vec4(0.92,0.91,0.82,1.0);
uniform float wear : hint_range(0.0,1.0)=0.25;
void fragment(){ float m=texture(paint_mask,UV).r; float n=texture(pavement_tex,UV*4.0).r; float p=m*smoothstep(wear,1.0,n); ALBEDO=mix(texture(pavement_tex,UV).rgb,paint_color.rgb,p); ROUGHNESS=mix(0.88,0.72,p); }
