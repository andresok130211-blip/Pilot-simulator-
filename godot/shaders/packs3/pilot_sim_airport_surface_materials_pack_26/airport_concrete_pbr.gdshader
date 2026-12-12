shader_type spatial;
uniform sampler2D albedo_tex : source_color, repeat_enable;
uniform sampler2D normal_tex : hint_normal, repeat_enable;
uniform sampler2D roughness_tex : hint_default_white, repeat_enable;
uniform sampler2D ao_tex : hint_default_white, repeat_enable;
uniform float uv_scale : hint_range(0.01,50.0)=1.0;
void fragment(){ vec2 u=UV*uv_scale; ALBEDO=texture(albedo_tex,u).rgb; NORMAL_MAP=texture(normal_tex,u).rgb; ROUGHNESS=texture(roughness_tex,u).r; AO=texture(ao_tex,u).r; METALLIC=0.0; }
