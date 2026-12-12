shader_type sky;

uniform vec3 sky_top : source_color = vec3(0.12,0.32,0.58);
uniform vec3 horizon_color : source_color = vec3(0.70,0.76,0.80);
uniform vec3 haze_color : source_color = vec3(0.77,0.79,0.80);
uniform float haze_strength : hint_range(0.0,1.0)=0.65;
uniform float haze_height : hint_range(0.001,0.3)=0.055;
uniform float haze_softness : hint_range(0.001,0.2)=0.045;
void sky(){
    vec3 d=normalize(EYEDIR);
    float h=max(d.y,0.0);
    vec3 base=mix(horizon_color,sky_top,pow(clamp(h,0.0,1.0),0.6));
    float band=1.0-smoothstep(haze_height,haze_height+haze_softness,h);
    float below=smoothstep(-0.12,0.0,d.y);
    float haze=band*haze_strength*below;
    COLOR=mix(base,haze_color,haze);
}
