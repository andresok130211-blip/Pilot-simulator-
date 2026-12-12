shader_type sky;

uniform vec3 zenith : source_color = vec3(0.075,0.12,0.25);
uniform vec3 mid_sky : source_color = vec3(0.55,0.28,0.31);
uniform vec3 horizon : source_color = vec3(1.0,0.52,0.25);
uniform vec3 sun_glow : source_color = vec3(1.0,0.42,0.16);
uniform float glow_size : hint_range(0.01,0.8)=0.22;
uniform float glow_strength : hint_range(0.0,4.0)=1.3;
void sky(){
    vec3 d=normalize(EYEDIR);
    float h=clamp(d.y,0.0,1.0);
    vec3 c=mix(horizon,mid_sky,smoothstep(0.0,0.34,h));
    c=mix(c,zenith,smoothstep(0.34,1.0,h));
    float sun=pow(max(0.0,1.0-abs(d.y)/glow_size),3.0);
    c+=sun_glow*sun*glow_strength;
    COLOR=c;
}
