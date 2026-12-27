// the after effects half: s_shake x2 with reflected edges, motion blur, flashes, a blurred copy behind and a sharp frame on top.
// raw gray 1458x1944 frames in, raw gray 1080x1920 out. args: captions.raw (ya8, one 1080x1920 picture per caption)
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
enum{SW=1458,SH=1944,W=1080,H=1920,CW=972,CH=1296,BW=180,BH=320};
#define B (60./135)
typedef struct{double beat,hit,flash,pinch,inv;}Cut; // hit: how hard. flash: overexposure. pinch: the radial frames. inv: a negative
static const Cut C[]={{0,.55,.5,0,0},{1,.35,.3,0,0},{2,.7,.8,0,0},{4,1,1.4,0,0},{8,1.35,2.4,1,1},{10,.6,.4,0,0},{12,1,1.3,0,0},{14,.4,0,0,0},{16,1.1,1.5,1,0},{18,.4,0,0,0},{20,1,1.4,0,0},{22,.4,0,0,0},
{24,1.35,2.4,1,1},{26,.8,.5,0,0},{28,.9,1,0,0},{30,.5,.3,0,0},{32,1.1,1.5,1,0},{34,.35,0,0,0},{36,1,1.3,0,0},{38,.35,0,0,0},{40,1.35,2.2,1,1},{42,.7,.5,0,0},{44,1,1.4,0,0},{46,.9,.5,0,0},{48,.9,1,0,0},{50,.9,.5,0,0},{52,1.35,2.2,1,0},{53,.4,.2,0,0},{54,.2,.12,0,0},{56,.4,.3,0,0},{58,.2,.12,0,0}};
enum{NC=sizeof C/sizeof*C};
static const struct{double a,b;int i;}CAP[]={{0,8,0},{8,16,1},{16,20,2},{20,24,3},{24,32,4},{32,36,5},{36,40,6},{40,44,1}};
static double hash(int n){n=(n<<13)^n;return 1-((n*(n*n*15731+789221)+1376312589)&0x7fffffff)/1073741824.;}
static double noise(double x,int s){int i=floor(x);double f=x-i;f=f*f*(3-2*f);return hash(i+s*57)*(1-f)+hash(i+1+s*57)*f;}
static double amp(double u,double len){if(u<0||u>len)return 0;double k=1-u/len;return(.72*exp(-u/.042)+.28*exp(-u/.13))*k;} // the graph: straight down, long tail
typedef struct{double x,y,z,r;}M;
static M at(double t){M m={0,0,0,0};for(int i=0;i<NC;i++){double u=t-C[i].beat*B,h=C[i].hit;if(u<-.09||u>.9)continue;
  if(u<0){if(h>=1&&i){double k=(u+.09)/.09;k*=k*k;m.z+=.16*h*k;m.r+=(i&1?1:-1)*.035*h*k;}continue;} // the run up, from the second tutorial
  double a=3*amp(u,.79),b=2*amp(u,.5),s=i*3.7,d=i&1?1:-1;
  // layer 1: amplitude 3, frequency 6, z 445, tilt 7.6
  double kick=exp(-u*2);m.z+=h*a*(445/1450.)*(.75*kick+.55*noise(u*6+s,1));m.r+=h*a*(7.6*M_PI/180)*(.7*d*kick+.6*noise(u*6+s,2));
  // layer 2: amplitude 2, frequency 4, phase 2.4, x 137, y 74, z 39, tilt 4.1
  double p=u*4*2+2.4+s;m.x+=h*b*137*1.25*(noise(p,3)*.8+.5*d*kick);m.y+=h*b*74*1.25*(noise(p,4)*.8+.5*kick);m.z+=h*b*(39/1450.)*noise(p,5);m.r+=h*b*(4.1*M_PI/180)*noise(p,6);}
 return m;}
static inline int fold(int v,int n){int p=2*n;v%=p;if(v<0)v+=p;return v<n?v:p-1-v;} // motion tile, mirrored
static unsigned char S[SH][SW];static float A[CH][CW],Q[BH][BW],T[BH][BW],O[H][W],mask[H][W],shade[H][W];
static inline float tap(float x,float y){int a=floorf(x),b=floorf(y);float u=x-a,v=y-b;int x0,x1,y0,y1;if(a>=0&&b>=0&&a<SW-1&&b<SH-1){x0=a;x1=a+1;y0=b;y1=b+1;}else{x0=fold(a,SW);x1=fold(a+1,SW);y0=fold(b,SH);y1=fold(b+1,SH);}
 return(S[y0][x0]*(1-u)+S[y0][x1]*u)*(1-v)+(S[y1][x0]*(1-u)+S[y1][x1]*u)*v;}
static float sd(float x,float y,float hw,float hh,float r){float a=fabsf(x)-hw+r,b=fabsf(y)-hh+r,c=fmaxf(a,0),d=fmaxf(b,0);return sqrtf(c*c+d*d)+fminf(fmaxf(a,b),0)-r;}
static void blur(int r){for(int k=0;k<3;k++){for(int y=0;y<BH;y++)for(int x=0;x<BW;x++){float s=0;for(int i=-r;i<=r;i++)s+=Q[y][fold(x+i,BW)];T[y][x]=s/(2*r+1);}for(int y=0;y<BH;y++)for(int x=0;x<BW;x++){float s=0;for(int i=-r;i<=r;i++)s+=T[fold(y+i,BH)][x];Q[y][x]=s/(2*r+1);}}}
int main(int c,char**v){int first=c>2?atoi(v[2]):0;FILE*f=fopen(v[1],"rb");static unsigned char cap[7][H][W][2];if(!f||fread(cap,1,sizeof cap,f)!=sizeof cap)return fprintf(stderr,"captions\n"),1;
 static unsigned char out[H][W];unsigned rng=1;
 for(int n=first;fread(S,1,sizeof S,stdin)==sizeof S;n++){double t=n/60.;
  double gain=1,lift=0,dip=1,pin=1,neg=0,con=1;
  for(int i=0;i<NC;i++){double u=t-C[i].beat*B+1e-6;if(u<0||u>.6)continue;double e=C[i].flash*exp(-u/.05);gain+=e;con+=.25*e;lift+=9*e;
   if(C[i].flash>=1)dip*=1-.5*exp(-pow((u-.15)/.045,2));if(C[i].pinch&&u<.075)pin=.16+.84*pow(u/.075,3);if(C[i].inv&&u>=.075&&u<.108)neg=1;}
  // sharp frame, averaged over the shutter
  M m0=at(t-.006),m1=at(t+.006);double mv=fabs(m1.x-m0.x)+fabs(m1.y-m0.y)+700*fabs(m1.z-m0.z)+700*fabs(m1.r-m0.r);int N=1+fmin(56,mv/1.1);if(mv<.05)N=1;
  double cut=-9;for(int i=0;i<NC;i++)if(C[i].beat*B<=t+1e-6)cut=C[i].beat*B;
  memset(A,0,sizeof A);
  for(int k=0;k<N;k++){double q=t+(N>1?((k+.5)/N-.5)*.0135:0);if(q<cut&&t>=cut)q=cut;M m=at(q);float z=1/exp(fmax(-.25,m.z)),cs=cos(m.r)*z*1.5f,sn=sin(m.r)*z*1.5f;
   #pragma omp parallel for schedule(static)
   for(int y=0;y<CH;y++)for(int x=0;x<CW;x++){float X=x+.5f-CW/2-m.x,Y=y+.5f-CH/2-m.y;if(pin<1){float r=sqrtf(X*X+Y*Y)/810+1e-4f,g=powf(r,pin-1);X*=g;Y*=g;}A[y][x]+=tap(SW/2+X*cs+Y*sn-.5f,SH/2-X*sn+Y*cs-.5f);}}
  float w=1.f/N;
  #pragma omp parallel for
  for(int y=0;y<CH;y++)for(int x=0;x<CW;x++){float p=A[y][x]*w;p=((p-70)*con+70)*gain*dip+lift*dip;if(neg)p=255-p;A[y][x]=p<0?0:p>255?255:p;}
  // the same thing again behind it, bigger and blurred
  for(int y=0;y<BH;y++)for(int x=0;x<BW;x++){float X=((x+.5f)/BW-.5f)*W/1.62f+CW/2,Y=((y+.5f)/BH-.5f)*H/1.62f+CH/2,s=0;for(int j=-1;j<=1;j++)for(int i=-1;i<=1;i++)s+=A[fold((int)(Y+j*1.3f),CH)][fold((int)(X+i*1.3f),CW)];Q[y][x]=s/9;}
  blur(4);
  double g=t<.7?1-pow(1-t/.7,4):1;float fz=.55+.45*g,over=t>26.2?fmax(0,1-(t-26.2)/.42):1; // the frame grows in, then it all goes black
  const unsigned char(*K)[W][2]=0;double ka=0;for(unsigned i=0;i<sizeof CAP/sizeof*CAP;i++)if(t>=CAP[i].a*B-1e-6&&t<CAP[i].b*B-1e-6){K=cap[CAP[i].i];ka=fmin(1,(t-CAP[i].a*B)/.08+.3);if(n<42)ka*=fmax(0,(t-.25)/.45);}
  #pragma omp parallel for
  for(int y=0;y<H;y++)for(int x=0;x<W;x++){float a=(x+.5f)/W*BW-.5f,b=(y+.5f)/H*BH-.5f;a=fminf(fmaxf(a,0),BW-1.001f);b=fminf(fmaxf(b,0),BH-1.001f);int i=a,j=b;a-=i;b-=j;float p=(Q[j][i]*(1-a)+Q[j][i+1]*a)*(1-b)+(Q[j+1][i]*(1-a)+Q[j+1][i+1]*a)*b;
   float ex=fminf(fminf(x,W-1-x)/70.f,fminf(y,H-1-y)/70.f);p*=.62f*(ex<1?.25f+.75f*ex*(2-ex):1);
   float X=x+.5f-W/2,Y=y+.5f-H/2,d=sd(X-10,Y-16,CW/2*fz,CH/2*fz,30);p*=1-.62f*(d<0?1:expf(-d/16));
   d=sd(X,Y,CW/2*fz,CH/2*fz,30*fz);float m=fminf(fmaxf(.5f-d,0),1);if(m>0){float u=X/fz+CW/2-.5f,q=Y/fz+CH/2-.5f;u=fminf(fmaxf(u,0),CW-1.001f);q=fminf(fmaxf(q,0),CH-1.001f);int e=u,h=q;u-=e;q-=h;float s=(A[h][e]*(1-u)+A[h][e+1]*u)*(1-q)+(A[h+1][e]*(1-u)+A[h+1][e+1]*u)*q;p+=(s-p)*m;}
   if(K){float l=K[y][x][1]/255.f*ka;p+=(K[y][x][0]-p)*l;}O[y][x]=p*over;}
  for(int y=0;y<H;y++)for(int x=0;x<W;x++){rng=rng*1664525u+1013904223u;float p=O[y][x];float e=((rng>>16)/65536.f-.5f)*(p>2?3.2f:0)+p+.5f;out[y][x]=e<0?0:e>255?255:e;}
  fwrite(out,1,sizeof out,stdout);}
 return 0;}
