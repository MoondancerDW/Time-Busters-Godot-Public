shader_type spatial;
render_mode unshaded,cull_disabled;
uniform float moonlight = 0.0;
varying vec3 land;
varying vec3 wp;
void vertex(){land=VERTEX;wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;}
float hash(vec3 key){vec3 p=fract(key*.1031);p+=dot(p,p.yzx+19.19);return fract((p.x+p.y)*p.z);}
float noise(vec3 p){vec3 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);
float a=mix(hash(i),hash(i+vec3(1,0,0)),f.x);
float b=mix(hash(i+vec3(0,1,0)),hash(i+vec3(1,1,0)),f.x);
float c=mix(hash(i+vec3(0,0,1)),hash(i+vec3(1,0,1)),f.x);
float d=mix(hash(i+vec3(0,1,1)),hash(i+vec3(1,1,1)),f.x);
return mix(mix(a,b,f.y),mix(c,d,f.y),f.z);}
void fragment(){
 if(wp.y < -1.407){discard;}
 float depth=-land.z; float l=COLOR.r;float slope=COLOR.g;float hue=COLOR.b;
 float coarse=noise(land*vec3(.30,.18,.205)),grain=noise(land*vec3(.69,.69,.7));
 vec3 hit=cross(dFdx(land),dFdy(land));hit*=inversesqrt(max(dot(hit,hit),1e-16));
 if(dot(hit,vec3(0.,.85,0.)-land)<0.){hit=-hit;}
 float sun=clamp(.52+.57*dot(hit,normalize(vec3(-.67,.65,.32))),.0,1.);
 float band=sin((land.y+.15*land.x+1.75*coarse)*1.55+.085*depth);
 float fissure=smoothstep(.54,.845,noise(vec3(land.x*.43,land.y*.082+land.x*.045,land.z*.51)));
 vec3 rock=mix(vec3(.217,.309,.342),vec3(.514,.502,.435),sun);
 rock=mix(rock,vec3(.39,.445,.415),(.14+.19*hue));
 rock*=.80+.23*l+(grain-.46)*.12+(coarse-.45)*.12+.049*band-.22*fissure*(1.-.50*slope);
 if(UV.x>.15&&UV.x<.40){rock=mix(rock,vec3(.305,.413,.315)*(.75+.29*sun),.58);}
 rock*=.78+.22*smoothstep(.04,.76,land.y);
 float snowline=(land.y-15.7)*.12+(.50*coarse+.19*grain-.28)+(slope-.61)*.80;
 if(UV.x>.5){snowline+=.30;}
 float snow=smoothstep(-.04,.105,snowline);
 vec3 ice=mix(vec3(.60,.72,.77),vec3(.91,.93,.88),smoothstep(.15,.95,sun)*.67+slope*.23);
 if(UV.x>.8){ rock=mix(vec3(.16,.265,.25),vec3(.305,.383,.31),hue)*(.77+.24*l);snow=0.; }
 vec3 result=mix(rock,ice,snow);
 float haze=.061+.48*smoothstep(22.,135.,depth);
 vec3 daylight=mix(result,vec3(.60,.70,.72),haze);
 ALBEDO=mix(daylight,daylight*vec3(.28,.43,.72),moonlight);
}
