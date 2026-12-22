shader_type spatial;
render_mode unshaded,blend_mix,depth_draw_never,cull_disabled;
uniform sampler2D screen_tex : hint_screen_texture,filter_linear;
uniform sampler2D mask_tex : hint_default_black,repeat_enable;
uniform float strength : hint_range(0.0,1.0)=0.2;
void fragment(){ float m=texture(mask_tex,UV).r; ALBEDO=texture(screen_tex,SCREEN_UV).rgb; ALPHA=m*strength; }
