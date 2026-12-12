shader_type sky;

uniform vec3 night_top : source_color = vec3(0.004,0.009,0.025);
uniform vec3 night_horizon : source_color = vec3(0.025,0.045,0.075);
uniform float star_density : hint_range(5.0,150.0)=85.0;
uniform float star_brightness : hint_range(0.0,4.0)=1.4;
uniform float twinkle_amount : hint_range(0.0,1.0)=0.18;

float hash(vec2 p){return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);}
void sky(){
    vec3 d=normalize(EYEDIR);
    float h=clamp(d.y,0.0,1.0);
    vec3 c=mix(night_horizon,night_top,pow(h,0.6));
    vec2 p=vec2(atan(d.z,d.x),asin(clamp(d.y,-1.0,1.0)))*star_density;
    vec2 cell=floor(p);
    float rnd=hash(cell);
    float star=step(0.992,rnd)*pow(max(0.0,1.0-length(fract(p)-0.5)*2.0),8.0);
    float twinkle=1.0-twinkle_amount*(0.5+0.5*sin(TIME*2.0+rnd*40.0));
    c+=vec3(0.72,0.82,1.0)*star*star_brightness*twinkle;
    COLOR=c;
}
