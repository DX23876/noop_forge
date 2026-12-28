// One painter for every landscape: sky, land, the air between, then the water that answers them. Nothing here names a place; what is
// special about one is in its place.json and its baked maps.
//
// Written in the part of the language that Android's AGSL has too, so that the same text carries over: no macros, no arrays with a moving
// index, loops with fixed bounds, functions that take values and give one value back. What differs is only the head (textures, uniforms)
// and the ten small functions that read a map.
#include <metal_stdlib>
using namespace metal;

struct SceneU {
  float2 size;        // points of the whole picture
  float  scale;       // pixels per point
  float  time;        // seconds, for air and water only
  float3 sunDir;      // where the disc stands (x right, y up, z into the picture)
  float  sunAlt;      // radians, the true one
  float3 moonDir;     float moonAlt;
  float  sunAz;       // the side the light comes from, for slopes and shadows
  float  moonAz;
  float  moonLit;     // lit part of the disc, 0 to 1
  float  moonWax;     // +1 lit on the right, -1 on the left
  float  mist;        // 0 clear, 1 thick
  float  haze;        // per km
  float  lamp;        // window light
  float  light;       // 0 dark appearance, 1 light appearance
  float  starTurn;    // sidereal turn
  float  offsetX;     // crop into the width of the place
  float  wind;
  float  extra; float disc;
  float  cap;         // cloud on the summit: recovery is not known yet. 0 none, 1 low
};
// Everything that belongs to one place.
struct PlaceU {
  float2 size;        // width of the place and height of the picture with land and sky
  float2 band;        // where the baked maps begin and how tall they are
  float  horizonY; float k;     // the camera: height of the horizon, tangent of one point
  float  eye;         // the eye above the water, km
  float  mistTop; float mistFrom; float mistTo;
  float2 capEdge;     // lower edge of the summit cloud when full, when gone
  float2 capTop; float2 capFrom; float capDist;
  float  nearTrees; float shore; float shoreSeen;      // km: everything nearer than the first is a near tree
  float2 lampAt; float2 chimney; float2 stars; float2 filterEdge;
  float  moonRadius;
  float3 lampColour; float3 rock; float3 snow; float3 woodA; float3 woodB; float3 deep; float3 chartWater; float3 filter;
};
struct Light { float3 sun,sunHi,z,h,moon,sunCl,ev,sunDisc,moonDisc,sunWater; };   // Air.swift works them out
constexpr sampler nea(filter::nearest,address::clamp_to_edge);
constexpr sampler lin(filter::linear,address::clamp_to_edge);
constexpr sampler rep(filter::linear,address::repeat);
struct Maps { texture2d<float> sky, form, ground, s1, s2, noi, land; };
// reading a map: on Android these are the only lines written anew, map.eval(uv * size)
static float4 noise(Maps m,float2 uv){ return m.noi.sample(rep,uv); }
static float3 skyMap(Maps m,float2 uv){ return m.sky.sample(lin,uv).rgb; }
static float4 formMap(Maps m,float2 uv){ return m.form.sample(lin,uv); }
static float  farMap(Maps m,float2 uv){ return m.form.sample(nea,uv).a; }
static float4 groundMap(Maps m,float2 uv){ return m.ground.sample(lin,uv); }
static float4 shadeA(Maps m,float2 uv){ return m.s1.sample(lin,uv); }
static float4 shadeB(Maps m,float2 uv){ return m.s2.sample(lin,uv); }
static float3 landMap(Maps m,float2 uv){ return m.land.sample(lin,uv).rgb; }

struct VO { float4 pos [[position]]; float2 uv; };
vertex VO vs(uint i [[vertex_id]]){ VO o; float2 p=float2((i<<1)&2,i&2); o.uv=p; o.pos=float4(p*float2(2,-2)+float2(-1,1),0,1); return o; }

constant float PI=3.14159265;
constant float RP=6360.;
static float lum(float3 c){ return dot(c,float3(.2126,.7152,.0722)); }

static float3 skyAt(Maps m,float2 pt,PlaceU pl){ return skyMap(m,float2(pt.x/pl.size.x,saturate(pt.y/pl.horizonY))); }
static float phase(float mu,float g){ return (1-g*g)/(4*PI*pow(1+g*g-2*g*mu,1.5)); }

// Low mist: a layer over the lake with a slowly moving, uneven top.
// x how much, y how lit
static float2 mistAlong(Maps mp,float3 rd,float dist,SceneU u,PlaceU pl,float jitter){
  float2 m=float2(0); if(u.mist<.01) return m; float T=1; const float N=14.; float a=pl.mistFrom,b=min(dist,pl.mistTo);
  if(b<=a) return m; float lr=log(b/a); float topMax=pl.mistTop; float lit=0,w=0;
  for(int i=0;i<14;i++){ float t=a*exp(lr*(float(i)+jitter)/N); float dt=t*lr/N; float3 p=float3(0,pl.eye,0)+rd*t; if(p.y>topMax) { if(rd.y>0) break; continue; }
    float2 w0=float2(u.time*.0040,u.time*.0011);
    float n=noise(mp,p.xz*float2(.085,.060)+w0).r*.62+noise(mp,p.xz*float2(.31,.21)+w0*2.1+.3).g*.38;
    float n2=noise(mp,float2(p.x*.9+w0.x*5,p.y*3.4+p.z*.33-w0.x*2)).b;
    float top=min(topMax,t*pl.k*(20.+34.*u.mist))*(.25+1.05*smoothstep(.32,.70,n));
    float h=p.y+(n2-.5)*.10*top; float d=(1.-smoothstep(top*.12,top,h))*(.35+.9*n); d*=u.mist*(2.6);
    float e=exp(-d*dt); float c=T*(1-e); lit+=c*(.45+.75*saturate(p.y/max(top,.01)))*(.62+.80*smoothstep(.34,.66,mix(n,n2,.4))); w+=c; T*=e; if(T<.01) break; }
  m.x=1-T; m.y=w>0?lit/w:1; return m; }
static float3 mistColour(Maps m,Light l,float2 pt,float3 rd,float s,SceneU u,PlaceU pl){
  float3 sun=l.sun, z=l.z, h=l.h, mo=l.moon;
  float3 near=skyAt(m,float2(pt.x,pl.horizonY-26),pl);
  float3 a=(z*1.5+h*1.3)*.36+near*.30; float mu=dot(rd,normalize(u.sunDir)); float mm=dot(rd,normalize(u.moonDir));
  float3 c=a*mix(.62,1.14,s)+sun*(.055+.55*phase(mu,.72))*s+mo*(.05+.40*phase(mm,.7))*s;
  // drops are white: under a red sun mist takes some of the colour, never all of it
  float red=smoothstep(1.05,1.9,c.r/max(c.b,1e-6))*smoothstep(1.25,1.9,c.r/max(c.g,1e-6)); return mix(c,mix(float3(lum(c)),c,.34)*float3(1.01,.98,1.05)*.90,red); }

static float2 hash22(float2 p){ float3 q=fract(p.xyx*float3(.1031,.1030,.0973)); q+=dot(q,q.yzx+33.33); return fract((q.xx+q.yz)*q.zy); }
static float3 stars(float2 pt,SceneU u,PlaceU pl){
  float2 c=pl.stars; float2 d=pt-c; float a=u.starTurn; float2 q=float2(d.x*cos(a)-d.y*sin(a),d.x*sin(a)+d.y*cos(a))+4000.; float3 o=float3(0);
  for(int n=0;n<2;n++){ float L=float(n); float cell=n==0?15.:41.; float2 g=floor(q/cell); float2 r=hash22(g+L*37.); float2 p=(g+.15+.7*r)*cell; float m=hash22(g+91.+L*13.).x; if(m>(n==0?.55:.50)) continue;
    float mag=pow(m/(.55),7.)*(n==0?.45:1.6)+.035; float dd=length(q-p); float rad=(n==0?.42:.62); float tw=.82+.18*sin(u.time*(1.2+2*r.x)+r.y*40);
    float t=hash22(g+7).y; float3 col=mix(float3(1,.86,.72),float3(.78,.87,1),smoothstep(.1,.7,t)); o+=col*mag*exp(-dd*dd/(rad*rad))*tw; }
  return o; }

// where a direction stands in the picture
static float2 spot(float3 d,PlaceU pl){ return float2(pl.size.x*.5+d.x/d.z/pl.k,pl.horizonY-d.y/d.z/pl.k); }
// rgb the disc, a how much of the point it covers
static float4 moonDisc(Maps m,float2 pt,SceneU u,PlaceU pl){
  if(u.moonDir.z<=0.) return float4(0); float R=pl.moonRadius; float2 d=(pt-spot(u.moonDir,pl))/R; float r=length(d); float cover=1.-smoothstep(1.-.6/R,1.+.6/R,r); if(cover<=0.) return float4(0);
  float z=sqrt(max(0.,1-r*r)); float ph=acos(clamp(2*u.moonLit-1,-1.,1.)); // 0 full, pi new
  float3 L=normalize(float3(u.moonWax*sin(ph)*.95,-.31*sin(ph),cos(ph))); float nl=dot(float3(d.x,d.y,z),L);
  float mar=noise(m,d*.075+float2(.37,.61)).r; float fine=noise(m,d*.22+.2).b; float alb=.62+.38*smoothstep(.36,.60,mar)-.12*(fine-.5); alb*=mix(1.,.9,r*r);
  return float4(float3(1,.965,.90)*(smoothstep(-.03,.22,nl)*alb+.012),cover); }

static float cloudField(Maps m,float2 q,float t){ float2 w=float2(t*.00035,t*.0001); float2 a=q*float2(.020,.034)+w; float n=noise(m,a).r; float n2=noise(m,a*float2(3.1,2.2)+n*.13+w).g; float n3=noise(m,a*float2(9.,5.)+n2*.10).b; return n*.60+n2*.29+n3*.11; }

// A cloud that sits on the mountain. The lake stays clear: not knowing is not a bad night.
static float capAt(Maps m,float3 rd,float dist,bool ground,SceneU u,PlaceU pl){
  if(u.cap<.01) return 0; float d=ground?dist:pl.capDist; float hgt=pl.eye+rd.y/rd.z*d; float2 q=rd.xy/rd.z*pl.capDist; float t=u.time;
  float n=noise(m,q*float2(.052,.105)+float2(t*.0011,0)).r*.60+noise(m,q*float2(.17,.31)+float2(t*.0024,t*.0004)).g*.28+noise(m,q*float2(.50,.90)+float2(t*.004,0)).b*.12-.5;
  float base=mix(pl.capEdge.y,pl.capEdge.x,u.cap); float f=smoothstep(base-.10,base+.42,hgt+n*1.5);
  float top=ground?1.:1-smoothstep(pl.capTop.x,pl.capTop.y,hgt+n*1.3); return f*top*(ground?smoothstep(pl.capFrom.x,pl.capFrom.y,dist):1.)*.97; }

// First pass: sky, terrain and the air between, linear light.
// the skyline seen from a slope in the direction of a light: eight baked directions, blended between the two nearest
static float skyline(float4 a,float4 b,float az){ float f=fract(az/(2.*PI)+1.)*8.; float4 da=abs(f-float4(0,1,2,3)),db=abs(f-float4(4,5,6,7)); return (dot(a,saturate(1.-min(da,8.-da)))+dot(b,saturate(1.-min(db,8.-db))))*(PI/2.5); }
static float grain(float2 p){ return fract(52.9829189*fract(dot(p,float2(.06711056,.00583715)))); }

static float4 landColour(Maps m,Light l,float2 pt,float2 px,SceneU u,PlaceU pl){
  float3 rd=normalize(float3((pt.x-pl.size.x*.5)*pl.k,(pl.horizonY-pt.y)*pl.k,1));
  float3 sun=l.sun,sunHi=l.sunHi,z=l.z,h=l.h,mo=l.moon,sunCl=l.sunCl; float ev=l.ev.x;
  float2 tuv=float2(pt.x/pl.size.x,(pt.y-pl.band.x)/pl.band.y); bool band=tuv.y>0.&&tuv.y<1.; float4 G=band?groundMap(m,tuv):float4(0); float cov=u.extra<-.5?0.:G.a;
  float3 col=skyAt(m,pt,pl);
  float mus=dot(rd,normalize(u.sunDir)),mum=dot(rd,normalize(u.moonDir));
  if(cov<.999&&u.extra>-.5){
    // sun disc
    float ang=acos(clamp(mus,-1.,1.)); float disc=1.-smoothstep(.005,.021,ang); float3 st=l.sunDisc; col+=st*(disc*60*u.disc*saturate(1-u.cap*2.)+8.*mix(.25,1.,u.disc)*exp(-ang*ang/(.045*.045))+1.3*exp(-ang/.10));
    // night sky
    float dark=(1.-smoothstep(.0022,.02,lum(z))); float el=saturate(rd.y*3.4); float4 mc4=moonDisc(m,pt,u,pl); float3 md=mc4.rgb; float mc=mc4.a*u.disc; 
    col+=stars(pt,u,pl)*dark*el*.10*(1-mc); float mAng=acos(clamp(mum,-1.,1.));
    float3 mt=l.moonDisc; float day=smoothstep(.004,.12,lum(z)); col=mix(col,mix(md*mt*(2.0/ev),col*(1+.50*lum(md)),day),mc); col+=mt*u.moonLit*(.010*exp(-mAng*mAng/(.05*.05))+.006*exp(-mAng/.09))*(1.-smoothstep(.02,.25,lum(z))) ;
    // thin high cloud, lit from where the light is
    float ty=6.5/max(rd.y+.012,.012); if(ty<260){ float2 q=rd.xz*ty; float c0=cloudField(m,q,u.time); float2 ld=normalize(u.sunDir.xz+1e-3)*3.2; float c1=cloudField(m,q+ld,u.time); float den=smoothstep(.505,.80,c0); den*=.72*(1.-smoothstep(60.,240.,ty)); float shade=saturate(.62+(c0-c1)*4.2);
      float3 cl=(z*1.3+h*.9)*.42+sunCl*(.045+.85*phase(mus,.55)+.10*phase(mus,-.2))*shade+mo*(.05+.45*phase(mum,.6))*shade; col=mix(col,cl,den); }
  }
  float dist=60;
  if(cov>.001){
    float4 F=formMap(m,tuv); float3 n=normalize(F.xyz*2-1); { float2 g1=noise(m,tuv*float2(21,16)).ba-.5,g3=noise(m,tuv*float2(63,41)+.3).ba-.5; n=normalize(n+float3(g1.x+.7*g3.x,.35*g3.y,g1.y+.7*g3.y)*.62*(1-G.g)*step(pt.y,pl.horizonY)); }      // wind has worked on the snow, frost on the rock
    dist=.05*exp2(F.w*10); float snow=G.r,forest=G.g; float warm=step(.52,G.b); float ao=warm>0?1:G.b*2; float hgt=pl.eye+rd.y/max(rd.z,.1)*dist;
    float4 a=shadeA(m,tuv),b=shadeB(m,tuv);
    float hs=skyline(a,b,u.sunAz),hm=skyline(a,b,u.moonAz);
    float dipS=-sqrt(2*max(hgt,.001)/RP); float al=max(u.sunAlt,-.02); float vs=smoothstep(-.012,.030,al-dipS*.6-hs),vm=smoothstep(-.02,.05,u.moonAlt-hm);
    float ea=max(al,.035); float3 L=float3(sin(u.sunAz)*cos(ea),sin(ea),cos(u.sunAz)*cos(ea)); float em=max(u.moonAlt,.05); float3 M=float3(sin(u.moonAz)*cos(em),sin(em),cos(u.moonAz)*cos(em));
    float3 rock=pl.rock*(.75+.5*noise(m,tuv*float2(9,7)).b); float3 wood=mix(pl.woodA,pl.woodB,noise(m,tuv*float2(6,11)).g); 
    float3 alb=mix(rock,wood,forest); alb=mix(alb,pl.snow,saturate(snow)); 
    float nl=saturate(dot(n,L)); float nlw=mix(nl,saturate(dot(n,L)*.6+.4)*.55,max(snow*.35,forest*.45)); float nm=saturate(dot(n,M)*.8+.2);
    float3 sl=mix(sun,sunHi,saturate(hgt/2.2)); float3 amu=(z*1.7*(.55+.45*n.y)+h*1.5*(.75-.25*n.y))*ao;
    float bounce=saturate(.35-.35*n.y)*.25; 
    float3 c=alb*(sl*nlw*vs*ao*1.75+mo*nm*vm*ao*1.5+amu*.66+ (sl*vs*.0+h)*bounce*.4);
    // light through the needles of the near trees and the snow's edge
    float back=pow(saturate(mus),6.)*forest*vs; c+=sl*back*.010*(1-ao*.6);
    c=mix(c,pl.lampColour*(2.1/ev)*u.lamp+c*.5,warm);
    // air between: haze takes the colour of the sky behind it
    float3 back0=skyAt(m,float2(pt.x,min(pt.y,pl.horizonY-34)),pl); float hz=u.haze*dist*exp(-max(hgt,0.)/2.4*.5); float3 bl=float3(.80,1.,1.32); float3 T=exp(-hz*bl); 
    float3 ins=back0*.92+sun*.05*phase(mus,.6); c=c*T+ins*(1-T);
    col=pt.y>pl.horizonY? c : mix(col,c,cov);
  }
  float jit=grain(px); 
  if(rd.y>-.0005||cov>.001){ float2 fog=mistAlong(m,rd,cov>.001?dist:pl.mistTo,u,pl,jit); col=mix(col,mistColour(m,l,pt,rd,fog.y,u,pl),fog.x); }
  { bool g=cov>.5; float f=capAt(m,rd,dist,g,u,pl); if(f>0){ float n=noise(m,float2(rd.x/rd.z,rd.y/rd.z)*float2(1.9,3.4)+float2(u.time*.0024,0)).g; float n2=noise(m,float2(rd.x/rd.z,rd.y/rd.z)*float2(6.5,10.)+float2(u.time*.004,0)).b;
      float up=saturate((pl.eye+rd.y/rd.z*pl.capDist-pl.capEdge.x-.18)/2.); col=mix(col,mistColour(m,l,pt,rd,.30+.45*up+1.1*(n-.5)+.4*(n2-.5),u,pl)*1.05,f); } }
  // smoke from the hut, nearly straight in the still air
  if(u.extra>-.5){ float2 ch=pl.chimney; float up=ch.y-pt.y; if(up>0&&up<90&&abs(pt.x-ch.x-up*.16)<14.){
      float w1=noise(m,float2(.13,up*.006+u.time*.010)).r-.5,w2=noise(m,float2(.57,up*.021+u.time*.034)).b-.5; float cx=ch.x+up*.10+up*up*.0011+(w1*26.+w2*9.)*saturate(up/40.); float wd=.75+.085*up; float dx=(pt.x-cx)/wd;
      float body=noise(m,float2(dx*.05+.2,up*.012+u.time*.020)).g; float den=.46*exp(-dx*dx)*exp(-up/26.)*smoothstep(.30,.62,body+.18*exp(-up/8.))*smoothstep(0.,1.2,up); col=mix(col,mistColour(m,l,pt,rd,.45,u,pl),den); } }
  // warm air around the window
  { float d=length(pt-pl.lampAt); col+=pl.lampColour*(u.lamp/ev)*(.11*exp(-d*d/9.)+(.012+.05*u.mist)*exp(-d/9.)); }
  return float4(col,1);
}

static float3 agx(float3 v){
  const float3x3 m=float3x3(float3(.842479062253094,.0423282422610123,.0423756549057051),float3(.0784335999999992,.878468636469772,.0784336),float3(.0792237451477643,.0791661274605434,.879142973793104));
  const float3x3 mi=float3x3(float3(1.19687900512017,-.0528968517574562,-.0529716355144438),float3(-.0980208811401368,1.15190312990417,-.0980434501171241),float3(-.0990297440797205,-.0989611768448433,1.15107367264116));
  v=m*max(v,1e-6); v=clamp(log2(v),-12.47393,4.026069); v=(v+12.47393)/16.5; float3 x=v,x2=x*x,x4=x2*x2; v=15.5*x4*x2-40.14*x4*x+31.96*x4-6.868*x2*x+.4298*x2+.1191*x-.00232;
  float l=lum(v); v=pow(max(v,0.),1.24)*1.05; l=lum(v); v=l+1.42*(v-l); v=mi*v; return saturate(v); }

static float2 wave(Maps m,float2 uv,float a,float f,float fp){ float2 x=float2(.004,0),y=float2(0,.004);
  return float2(noise(m,uv+x).b-noise(m,uv-x).b,noise(m,uv+y).a-noise(m,uv-y).a)*a/(1.+pow(fp*f*3.,2.)); }
static float2 ripple(Maps m,float2 p,float d,SceneU u,PlaceU pl){ // slope of the water at a point (km)
  float2 q=p*1000.; float t=u.time; float w=noise(m,q*float2(.0011,.0021)+t*.0006).r; float a=mix(.05,.55,smoothstep(.46,.70,w))*u.wind;
  float fade=1./(1.+d*2.2); a*=1./(1.+d*.55); float fp=d*d*pl.k/pl.eye*1000.;       // metres of water under one point of the picture
  float2 s=wave(m,q*float2(.0070,.0100)+float2(t*.0040,t*.0024),.62,.0100,fp)+wave(m,q*float2(.021,.031)+float2(-t*.009,t*.007),.42*fade*1.6,.031,fp)
    +wave(m,q*float2(.060,.088)+float2(t*.017,t*.013),.26*fade*1.4,.088,fp)+wave(m,q*float2(.19,.30)+float2(-t*.03,t*.024),.16*fade,.30,fp);
  return s*a; }
// how far the land stands at a point of the picture; 60 where there is only sky
static float farAt(Maps m,float2 pt,PlaceU pl){ float2 uv=float2(clamp(pt.x,1.,pl.size.x-1.)/pl.size.x,(clamp(pt.y,1.,pl.size.y-1.)-pl.band.x)/pl.band.y); if(uv.y<=0.||uv.y>=1.) return 60.; return groundMap(m,uv).a>.5?.05*exp2(farMap(m,uv)*10.):60.; }

// Second pass: the lake answers, then the picture is developed.
static float3 lakeColour(Maps m,Light l,float2 pt,float2 px,SceneU u,PlaceU pl){
  float2 LS=pl.size; float ev=l.ev.x; float3 col; float H=pl.horizonY,W=pl.size.x;
  float cov=0; float2 guv=float2(pt.x/W,(pt.y-pl.band.x)/pl.band.y); if(guv.y>0.&&guv.y<1.) cov=groundMap(m,guv).a;
  col=landMap(m,min(pt,LS-1.)/LS);
  if(pt.y>H-.5&&cov<.999){
    float3 rd=normalize(float3((pt.x-W*.5)*pl.k,(H-max(pt.y,H+.35))*pl.k,1)); float t=pl.eye/-rd.y; float2 p=(rd*t).xz; float zc=t*rd.z;
    float2 sl=ripple(m,p,t,u,pl); float gr=saturate(-rd.y);
    float3 refl=float3(0); float sw=0; float spread=1.2+min(t,3.)*2.2; 
    const int looks=pt.y>H+150.?0:(pt.y>H+70.?1:2);     // further down the water is dark and one look is enough
    // Two mirrors in one: the trees on the near bank stand at one known distance, everything behind them is searched for. A single search
    // jumps between a branch and the mountain behind it and leaves black grains in the water.
    float2 rough=float2(sl.x*150.,-abs(sl.y)*1500.*(.25+gr*2.)+sl.y*500.*(.25+gr*2.));
    for(int n=-2;n<=2;n++){ float i=float(n); if(abs(i)>float(looks)+.5) continue; float w=1.-.28*abs(i); float zz=max(zc*1.15,.7); float2 sp=float2(0);
      for(int it=0;it<4;it++){ sp=float2(pt.x,2.*H-pt.y+2.*pl.eye/(zz*pl.k))+rough; sp.y=min(sp.y+i*spread*.8,H+60.); float dd=farAt(m,sp,pl); zz=mix(zz,max(dd<pl.nearTrees?3.:dd,zc),it<2?.75:.4); }
      if(sp.y>H-2.&&groundMap(m,float2(sp.x/W,(sp.y-pl.band.x)/pl.band.y)).a<.7) sp.y=H-2.;
      for(int k=0;k<3;k++){ if(sp.y<=2.||farAt(m,sp,pl)>=pl.nearTrees) break; sp.x+=(sp.x>W*.5?-1.:1.)*(9.+7.*float(k)); }      // look past a near tree at what it hides
      float3 r; if(sp.y>2) r=landMap(m,float2(clamp(sp.x,1.,W-1.),sp.y)/LS); else r=skyAt(m,float2(sp.x,max(sp.y,0.)),pl);
      if(zc<pl.shoreSeen){ float2 q=float2(pt.x,2.*H-pt.y+2.*pl.eye/(pl.shore*pl.k))+float2(rough.x*.55,(sl.y*420.-abs(sl.y)*260.)*(.25+gr*2.)); q.y+=i*spread*.7; if(q.y>pl.band.x+2.&&q.y<LS.y-2.){ float c=groundMap(m,float2(q.x/W,(q.y-pl.band.x)/pl.band.y)).a*step(farAt(m,q,pl),pl.nearTrees); r=mix(r,landMap(m,q/LS),c); } }
      refl+=r*w; sw+=w; }
    refl/=sw; float3 n=normalize(float3(-sl.x*3.,1,-sl.y*3.)); float cs=saturate(dot(n,-rd)); float F=.02+.98*pow(1-cs,5.);
    float3 z=l.z,h=l.h,sun=l.sun,mo=l.moon; float3 deep=(z*1.4+h+sun*.10+mo*.10)*pl.deep;
    float3 wc=mix(deep,refl,F);
    // the light's path on the water
    float3 S=normalize(u.sunDir),Mo=normalize(u.moonDir); float2 g2=sl; 
    float fall=exp(-pow(max(pt.y-H-30.,0.)/150.,1.5));
    float seen=0; { float2 sp=spot(S,pl); for(int i=-1;i<=1;i++){ float2 q=float2((sp.x+float(i)*3.)/W,(sp.y-pl.band.x)/pl.band.y); seen+=q.y<0.?1.:1.-groundMap(m,q).a; } seen=mix(.07,1.,seen/3); }
    { float3 hv=normalize(S-rd); float sx=(hv.x/hv.y+g2.x*5.),sz=(hv.z/hv.y+g2.y*6.); float g=exp(-(sx*sx/(.0030+.0025*t)+sz*sz/(.030))); wc+=l.sunWater*g*F*2.4*fall*seen*step(0.,S.y+.01); }
    { float3 hv=normalize(Mo-rd); float sx=(hv.x/hv.y+g2.x*5.),sz=(hv.z/hv.y+g2.y*6.); float g=exp(-(sx*sx/(.0030+.0022*t)+sz*sz/(.030))); wc+=mo*g*F*5.0*fall; }
    float2 fog=mistAlong(m,rd,t,u,pl,grain(px)); wc=mix(wc,mistColour(m,l,pt,rd,fog.y,u,pl),fog.x);
    // where the night's chart hangs the water is quiet
    float calm=max(u.extra,0.)*smoothstep(H+6.,H+84.,pt.y); { float down=saturate((pt.y-H-60.)/300.); float shaft=exp(-pow((pt.x-spot(Mo,pl).x)/70.,2.))*exp(-down*2.6); wc=mix(wc,(z*1.5+h)*pl.chartWater*(1-.62*down)+mo*float3(.022,.046,.062)*shaft+.04*min(refl,h)*F,calm); }
    col=mix(wc,col,cov);
  }
  // a graduated filter, as over a lens: the sky behind the figures is held back so that words stay readable
  float bright=smoothstep(.004,.05,l.ev.y); float grad=1-smoothstep(H-pl.filterEdge.x,H-pl.filterEdge.y,pt.y); float lt=u.light*smoothstep(.55,1.2,l.ev.y);   // only a bright sky is exposed for dark words
  { float a=length(pt-spot(u.sunDir,pl))*pl.k; grad*=1.-.80*exp(-a*a/.0017)*step(0.,u.sunAlt)*u.disc; }      // the sun burns through it
  grad*=1.-.62*cov*step(pt.y,H);        // it holds back the sky, much less the land in front of it
  col*=ev*(1+.85*lt)*mix(float3(1),pl.filter,u.extra<-.5?0.:grad*bright*(1-lt)); 
  col=agx(col*1.0);
  // light appearance: the lake lies under bright air
  { float3 zz=mix(skyAt(m,float2(40.,H-40.),pl),skyAt(m,float2(W-40.,H-40.),pl),smoothstep(0.,W,pt.x))*1.3+l.h*.7; zz/=max(max(zz.r,zz.g),max(zz.b,1e-6)); zz=mix(float3(lum(zz)),zz,.8); float3 air=mix(float3(.95,.955,.965),zz,.21)*mix(.88,1.,bright); float g=u.light*(1-cov)*smoothstep(H+30.+225.*max(u.extra,0.),H+230.+130.*max(u.extra,0.),pt.y)*.92; col=mix(col,air,g); }
  col+=(grain(px+7.)+grain(px.yx+31.)-1.)/255.;
  return col;
}


// The two passes. Android calls the same two functions from its own main().
fragment float4 land(VO in [[stage_in]], constant SceneU& u [[buffer(0)]], constant PlaceU& pl [[buffer(1)]], constant Light& l [[buffer(2)]], texture2d<float> sky [[texture(0)]], texture2d<float> form [[texture(1)]], texture2d<float> ground [[texture(2)]], texture2d<float> s1 [[texture(3)]], texture2d<float> s2 [[texture(4)]], texture2d<float> noi [[texture(5)]]){
  Maps m={sky,form,ground,s1,s2,noi,noi}; return landColour(m,l,in.uv*pl.size,in.pos.xy,u,pl); }
fragment float4 lake(VO in [[stage_in]], constant SceneU& u [[buffer(0)]], constant PlaceU& pl [[buffer(1)]], constant Light& l [[buffer(2)]], texture2d<float> sky [[texture(0)]], texture2d<float> form [[texture(1)]], texture2d<float> ground [[texture(2)]], texture2d<float> noi [[texture(5)]], texture2d<float> land [[texture(6)]]){
  Maps m={sky,form,ground,noi,noi,noi,land}; return float4(lakeColour(m,l,in.uv*u.size+float2(u.offsetX,0),in.pos.xy,u,pl),1); }
