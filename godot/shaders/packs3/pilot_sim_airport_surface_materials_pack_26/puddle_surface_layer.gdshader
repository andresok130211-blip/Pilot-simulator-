shader_type spatial;
render_mode blend_mix,depth_draw_opaque,cull_disabled;
uniform sampler2D normal_tex : hint_normal, repeat_enable;
uniform sampler2D mask_tex : hint_default_black, repeat_enable;
uniform vec4 water_color : source_color=vec4(0.2,0.25,0.29,1.0);
uniform float opacity : hint_range(0.0,1.0)=0.75;
void fragment(){ vec2 u=UV+vec2(TIME*0.03,TIME*0.013); NORMAL_MAP=texture(normal_tex,u).rgb; ALBEDO=water_color.rgb; ROUGHNESS=0.08; ALPHA=texture(mask_tex,UV).r*opacity; }
