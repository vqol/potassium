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
// the kicks in between the cuts, off the song itself: every beat, and the one just before the last beat of each bar
static struct{double beat,hit;}K2[128];static int nk;
static void kicks(void){for(int q=2;q<59*4;q++){int bar=q%16,on=q%4==0,cut=0;if(!on&&bar!=11)continue;for(int i=0;i<NC;i++)if(fabs(C[i].beat*4-q)<1)cut=1;if(cut)continue;double b=q/4.;K2[nk].beat=b;K2[nk++].hit=(on?.42:.3)*(b<8?.6:b>=52?.45:1);}}
static double hash(int n){n=(n<<13)^n;return 1-((n*(n*n*15731+789221)+1376312589)&0x7fffffff)/1073741824.;}
static double noise(double x,int s){int i=floor(x);double f=x-i;f=f*f*(3-2*f);return hash(i+s*57)*(1-f)+hash(i+1+s*57)*f;}
#include "count.h"
typedef struct{double x,y,z,r;}M;
// the graph: after effects' own bezier, with the handle set so it gives the numbers on screen in the tutorial. u is 0 to 1
static double drop(double u,double k){if(u<0||u>=1)return 0;double s=cbrt(u),o=1-s;return o*o*o+3*o*o*s*k;}
#define L1(u) (3*drop((u)*19/14,.10)) // tutorial 1, first shake: 3 to 0 over 14 frames of 19
#define L2(u) (2*drop((u)*19/15,.33)) // its second shake: 2 to 0 over 15
static double swell(double u){if(u<-.3||u>.65)return 0;if(u<0){double k=(u+.3)/.3;return 1.67*k*(1.5-.5*k*k);}return 1.67*(exp(-pow(u/.105,1.45))*.86+.14*(1-u/.65)*(1-u/.65));} // tutorial 2: 0, 1.67 at frame 6, 0 at frame 19, of 20. the peak lands on the cut
static double one(double x,int s){return .8*noise(x,s)+(.8*-noise(0,s)+1)*exp(-x*1.1);} // sapphire's shake always starts from the same place: this one starts at 1
static M at(double t){M m={0,0,0,0};double R=M_PI/180;
 for(int i=0;i<NC;i++){double u=t-C[i].beat*B,h=C[i].beat>=53?C[i].hit:C[i].flash>=.75?.75+.5*C[i].hit:1.6*C[i].hit,d=i&1?1:-1;
  if(C[i].flash>=.75){if(u<0||u>.8)continue;double a=h*L1(u),b=h*L2(u),f=u*6,p=u*4+2.4;
   // amplitude 3, frequency 6, z 445, tilt 7.6
   m.z+=a*445/1450.*one(f,1);m.r+=a*7.6*R*(C[i].hit>1.3?.7:1)*d*one(f,2);
   // amplitude 2, frequency 4, phase 2.4, x 137, y 74, z 39, tilt 4.1
   m.x+=b*137*d*one(p-2.4,3);m.y+=b*74*one(p-2.4,4);m.z+=b*39/1450.*noise(p,5);m.r+=b*4.1*R*noise(p,6);
  }else{double a=h*swell(u),f=(u+.3)*4.7;if(!a)continue;
   // amplitude 1.67, frequency 4.7, x 207 with phase 2.1, y 132, z 56, tilt 4.5
   m.x+=a*207*d*noise(f+2.1,7);m.y+=a*132*noise(f,8);m.z+=a*56/1450.*(1+noise(f,9));m.r+=a*4.5*R*d*noise(f,10);}}
 for(int i=0;i<nk;i++){double u=t-K2[i].beat*B,d=i&1?1:-1;if(u<0||u>.8)continue;double a=K2[i].hit*L1(u),b=K2[i].hit*L2(u);
  m.z+=a*445/1450.*one(u*6,1);m.r-=a*7.6*R*.6*d*one(u*6,2);m.x-=b*137*d*one(u*4,3);m.y+=b*74*(i&2?1:-1)*one(u*4,4);}
 // creeps in between the cuts, so there's something to snap back from
 {double c=0,n=60;for(int i=0;i<NC;i++){if(C[i].beat*B<=t+1e-6)c=C[i].beat;else{n=C[i].beat;break;}}double p=(t/B-c)/(n-c);if(c>=8&&c<52)m.z+=.07*p*p;}
 // the jitter that never stops
 double j=t>8*B&&t<52*B?1.6:1;m.x+=j*(5.5*noise(t*9,21)+2.5*noise(t*17,22));m.y+=j*(4.5*noise(t*9+40,23)+2*noise(t*17+9,24));m.r+=j*.0045*noise(t*7,25);m.z+=.012+.005*noise(t*6,26);
 return m;}
static inline int fold(int v,int n){int p=2*n;v%=p;if(v<0)v+=p;return v<n?v:p-1-v;} // motion tile, mirrored
static unsigned char S[SH][SW];static float A[CH][CW],E[CH][CW],Q[BH][BW],T[BH][BW],O[H][W],mask[H][W],shade[H][W];
static inline float tap(float x,float y){int a=floorf(x),b=floorf(y);float u=x-a,v=y-b;int x0,x1,y0,y1;if(a>=0&&b>=0&&a<SW-1&&b<SH-1){x0=a;x1=a+1;y0=b;y1=b+1;}else{x0=fold(a,SW);x1=fold(a+1,SW);y0=fold(b,SH);y1=fold(b+1,SH);}
 return(S[y0][x0]*(1-u)+S[y0][x1]*u)*(1-v)+(S[y1][x0]*(1-u)+S[y1][x1]*u)*v;}
static float sd(float x,float y,float hw,float hh,float r){float a=fabsf(x)-hw+r,b=fabsf(y)-hh+r,c=fmaxf(a,0),d=fmaxf(b,0);return sqrtf(c*c+d*d)+fminf(fmaxf(a,b),0)-r;}
static void blur(int r){for(int k=0;k<3;k++){for(int y=0;y<BH;y++)for(int x=0;x<BW;x++){float s=0;for(int i=-r;i<=r;i++)s+=Q[y][fold(x+i,BW)];T[y][x]=s/(2*r+1);}for(int y=0;y<BH;y++)for(int x=0;x<BW;x++){float s=0;for(int i=-r;i<=r;i++)s+=T[fold(y+i,BH)][x];Q[y][x]=s/(2*r+1);}}}
int main(int c,char**v){kicks();if(c==2&&!strcmp(v[1],"test")){ // against what the tutorials show on screen
  printf("shake 1  f6 %.3f (.079)  f7 %.3f (.057)  f10 %.3f (.021)\nshake 2  f8 %.3f (.071)  f10 %.3f (.035)\n",L1(6/19.),L1(7/19.),L1(10/19.),L2(8/19.),L2(10/19.));
  M z=at(8*B);printf("on the drop: zoom %.2f tilt %.1f x %.0f y %.0f\n",exp(z.z),z.r*180/M_PI,z.x,z.y);for(int i=0;i<=20;i+=2)printf("%.2f ",swell(i/20.-.3));puts("");return 0;}
 int first=c>2?atoi(v[2]):0;FILE*f=fopen(v[1],"rb");static unsigned char cap[7][H][W][2];if(!f||fread(cap,1,sizeof cap,f)!=sizeof cap)return fprintf(stderr,"captions\n"),1;
 static unsigned char out[H][W];unsigned rng=1;
 for(int n=first;fread(S,1,sizeof S,stdin)==sizeof S;n++){double t=n/60.;
  double gain=1,lift=0,dip=1,pin=1,neg=0,con=1,echo=0;
  for(int i=0;i<NC;i++){double u=t-C[i].beat*B+1e-6;if(u<0||u>.6)continue;double e=C[i].flash*exp(-u/.05);gain+=e;con+=.25*e;lift+=9*e;
   if(C[i].flash>=1)dip*=1-.5*exp(-pow((u-.15)/.045,2));if(C[i].pinch&&u<.075)pin=.16+.84*pow(u/.075,3);if(C[i].inv&&u>=.075&&u<.108)neg=1;
   if(!C[i].pinch&&C[i].hit>=.5&&C[i].beat<53)pin=fmin(pin,1-.45*exp(-u/.045));if(C[i].hit>=.5&&C[i].beat<53)echo=fmax(echo,.75*fmin(1.2,C[i].hit)*exp(-u/.075));con+=.8*fmin(1,C[i].hit)*exp(-u/.12);}
  for(int i=0;i<NC;i++){double l=C[i].beat*B-t;if(C[i].beat>=4&&C[i].beat<53&&C[i].hit>=.5&&l>.004&&l<.046)dip*=.1;} // two black frames, then the hit
  for(int i=0;i<nk;i++){double u=t-K2[i].beat*B+1e-6,h=K2[i].hit;if(u<0||u>.5)continue;gain+=1.1*h*exp(-u/.05);con+=1.3*h*exp(-u/.1);pin=fmin(pin,1-.6*h*exp(-u/.04));echo=fmax(echo,1.1*h*exp(-u/.06));}
  // sharp frame, averaged over the shutter
  M m0=at(t-.006),m1=at(t+.006);double mv=fabs(m1.x-m0.x)+fabs(m1.y-m0.y)+700*fabs(m1.z-m0.z)+700*fabs(m1.r-m0.r);int N=4+fmin(64,mv/.8);
  double cut=-9;for(int i=0;i<NC;i++)if(C[i].beat*B<=t+1e-6)cut=C[i].beat*B;for(int i=0;i<nk;i++)if(K2[i].beat*B<=t+1e-6)cut=fmax(cut,K2[i].beat*B);
  memset(A,0,sizeof A);
  for(int k=0;k<N;k++){double q=t+((k+.5)/N-.5)*.019;float jx=((k*2+1)%4)*.25f-.375f,jy=(k%4)*.25f-.375f;if(q<cut&&t>=cut)q=cut;M m=at(q);float z=1/exp(fmax(-.25,m.z)),cs=cos(m.r)*z*1.5f,sn=sin(m.r)*z*1.5f;
   #pragma omp parallel for schedule(static)
   for(int y=0;y<CH;y++)for(int x=0;x<CW;x++){float X=x+.5f+jx-CW/2-m.x,Y=y+.5f+jy-CH/2-m.y;if(pin<1){float r=sqrtf(X*X+Y*Y)/810+1e-4f,g=powf(r,pin-1);X*=g;Y*=g;}A[y][x]+=tap(SW/2+X*cs+Y*sn-.5f,SH/2-X*sn+Y*cs-.5f);}}
  float w=1.f/N;
  if(echo>.04){ // it leaves bigger, dimmer copies of itself behind
   memcpy(E,A,sizeof A);
   #pragma omp parallel for
   for(int y=0;y<CH;y++)for(int x=0;x<CW;x++){float b=0;for(int k=1;k<=3;k++){float z=1/(1+.11f*k),X=(x-CW/2)*z+CW/2,Y=(y-CH/2)*z+CH/2;int i=X,j=Y;float u=X-i,v=Y-j;if(i>CW-2)i=CW-2;if(j>CH-2)j=CH-2;b=fmaxf(b,((E[j][i]*(1-u)+E[j][i+1]*u)*(1-v)+(E[j+1][i]*(1-u)+E[j+1][i+1]*u)*v)*(1.12f-.24f*k));}A[y][x]=fmaxf(A[y][x],b*fmin(1,echo));}}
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
  count(t,O);
  for(int y=0;y<H;y++)for(int x=0;x<W;x++){rng=rng*1664525u+1013904223u;float p=O[y][x];float e=((rng>>16)/65536.f-.5f)*(p>2?3.2f:0)+p+.5f;out[y][x]=e<0?0:e>255?255:e;}
  fwrite(out,1,sizeof out,stdout);}
 return 0;}
