shader_type spatial;

uniform vec4 fog_color : source_color = vec4(0.58,0.67,0.75,1.0);
uniform float fog_start : hint_range(0.0,5000.0)=500.0;
uniform float fog_end : hint_range(1.0,10000.0)=3500.0;
uniform float fog_curve : hint_range(0.2,5.0)=1.35;

void fragment(){
    ALBEDO=vec3(1.0);
    ROUGHNESS=1.0;
    float dist=length(VERTEX);
    float f=clamp((dist-fog_start)/max(fog_end-fog_start,0.001),0.0,1.0);
    FOG=vec4(fog_color.rgb,pow(f,fog_curve));
}
