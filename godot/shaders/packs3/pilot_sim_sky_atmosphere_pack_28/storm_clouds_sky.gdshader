shader_type sky;

uniform vec3 storm_horizon : source_color = vec3(0.30, 0.34, 0.39);
uniform vec3 storm_zenith : source_color = vec3(0.055, 0.075, 0.105);
uniform vec3 cloud_tone : source_color = vec3(0.19, 0.22, 0.26);
uniform float cloud_scale : hint_range(1.0, 80.0) = 16.0;
uniform float darkness : hint_range(0.0, 2.0) = 1.0;
uniform float wind_speed : hint_range(0.0, 0.1) = 0.006;
uniform float lightning_flash : hint_range(0.0, 5.0) = 0.0;

float hash(vec2 p){return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);}
float noise2(vec2 p){vec2 i=floor(p),f=fract(p);f=f*f*(3.0-2.0*f);return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+vec2(1,1)),f.x),f.y);}
void sky(){
    vec3 d=normalize(EYEDIR);
    float h=clamp(d.y,0.0,1.0);
    vec3 base=mix(storm_horizon,storm_zenith,pow(h,0.65));
    vec2 p=d.xz/max(d.y+0.18,0.18);
    p=p*cloud_scale+vec2(TIME*wind_speed,0.0);
    float n=noise2(p)*0.65+noise2(p*2.1)*0.35;
    float cloud=smoothstep(0.28,0.72,n);
    vec3 col=mix(base,cloud_tone,cloud*0.78);
    col+=vec3(0.62,0.70,0.82)*lightning_flash;
    COLOR=col*darkness;
}
