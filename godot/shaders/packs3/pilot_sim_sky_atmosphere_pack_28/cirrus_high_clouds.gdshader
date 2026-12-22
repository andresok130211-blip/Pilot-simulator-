shader_type sky;

uniform vec3 sky_color : source_color = vec3(0.18, 0.38, 0.66);
uniform vec3 horizon_color : source_color = vec3(0.72, 0.78, 0.83);
uniform vec3 cirrus_color : source_color = vec3(0.86, 0.90, 0.96);
uniform float cirrus_density : hint_range(0.0, 1.0) = 0.42;
uniform float cirrus_scale : hint_range(2.0, 100.0) = 42.0;
uniform float wind_speed : hint_range(0.0, 0.1) = 0.008;

float hash(vec2 p) { return fract(sin(dot(p, vec2(41.7, 289.3))) * 951.1357); }
float noise2(vec2 p) {
    vec2 i=floor(p), f=fract(p); f=f*f*(3.0-2.0*f);
    return mix(mix(hash(i),hash(i+vec2(1.0,0.0)),f.x),
               mix(hash(i+vec2(0.0,1.0)),hash(i+vec2(1.0,1.0)),f.x),f.y);
}
void sky() {
    vec3 d=normalize(EYEDIR);
    float h=clamp(d.y,0.0,1.0);
    vec3 base=mix(horizon_color,sky_color,pow(h,0.65));
    vec2 p=d.xz/max(d.y+0.12,0.12);
    p*=cirrus_scale;
    p+=vec2(TIME*wind_speed,TIME*wind_speed*0.21);
    float n=noise2(p)+0.35*noise2(p*2.7);
    float streak=pow(clamp(n,0.0,1.0),5.0);
    float band=smoothstep(0.18,0.62,d.y);
    float c=clamp(streak*cirrus_density*band,0.0,0.7);
    COLOR=mix(base,cirrus_color,c);
}
