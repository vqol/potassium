// "one, two, three": little 3d balloons in the bottom left corner, on the words. each is a fat tube round a few lines, ray marched.
enum{PN=440,PX=128,PY=1392}; // size of the patch it draws in, and where the middle of it goes
#define PS 58.f // pixels per unit. a number is about 2.4 tall
typedef struct{float ax,ay,bx,by,ra,rb;}Seg;
static Seg G[3][64];static int gn[3];
static void put(int g,float ax,float ay,float bx,float by,float ra,float rb){G[g][gn[g]++]=(Seg){ax,ay,bx,by,ra,rb};}
static void arc(int g,float x,float y,float r,float a,float b){for(int i=0;i<26;i++){float p=(a+(b-a)*i/26)*M_PI/180,q=(a+(b-a)*(i+1)/26)*M_PI/180;put(g,x+r*cosf(p),y+r*sinf(p),x+r*cosf(q),y+r*sinf(q),.31,.31);}}
static void glyphs(void){float x=0;
 put(0,x-.3,.5,x+.08,.84,.29,.31);put(0,x+.08,.84,x+.08,-.86,.31,.33);
 arc(1,x,.42,.44,165,-35);put(1,x+.36,.17,x-.42,-.84,.31,.31);put(1,x-.42,-.84,x+.46,-.84,.31,.31);
 arc(2,x-.04,.44,.42,145,-80);arc(2,x-.04,-.42,.46,80,-145);}
static float ball(int g,float x,float y,float z){float d=9;for(int i=0;i<gn[g];i++){Seg s=G[g][i];float bx=s.bx-s.ax,by=s.by-s.ay,h=((x-s.ax)*bx+(y-s.ay)*by)/(bx*bx+by*by+1e-9f);h=h<0?0:h>1?1:h;float u=x-s.ax-bx*h,v=y-s.ay-by*h,e=sqrtf(u*u+v*v+z*z)-s.ra-(s.rb-s.ra)*h;if(e<d)d=e;}return d;}
static inline float ss(float a,float b,float x){x=(x-a)/(b-a);x=x<0?0:x>1?1:x;return x*x*(3-2*x);}
static float shine(float nx,float ny,float nz){ // white rubber under a softbox, with a window in it
 float dif=nx*-.42f+ny*.68f+nz*.6f,rx=2*nz*nx,ry=2*nz*ny,rz=2*nz*nz-1,c=62+165*ss(-.75f,.75f,dif);
 c*=.42f+.58f*ss(.05f,.62f,nz);c+=50*ss(.35f,.0f,nz)*ss(-.2f,-.9f,ny); // dark rim, a little light bounced up from below
 float w=ss(.30f,.42f,ry)*ss(.93f,.80f,ry)*ss(-.80f,-.68f,rx)*ss(.12f,.0f,rx)*ss(-.1f,.1f,rz);return c+(255-c)*w;}
static const double CB[]={0,1,2,4,5,6};static const int CG[]={0,1,2,0,1,2};
// where it is at time t: which number, how far round, how big, how squashed. 0 if there's none
static int pose(double t,int*g,double*yaw,double*tilt,double*sc,double*sq){int k=-1;for(int i=0;i<6;i++)if(t>=CB[i]*B-1e-6)k=i;double end=k==5?3.47:k>=0?CB[k+1]*B:0;if(k<0||t>=end)return 0;
 double u=t-CB[k]*B,left=end-t,o=1-exp(-u*13)*cos(u*21);*g=CG[k];
 *yaw=-100*(1-o)+14*sin(u*5);                    // comes round from side on, goes past, comes back
 if(CG[k]==2&&u>.36){double q=ss(.36,.80,u);*yaw+=360*q;}  // three gets held, so it goes all the way round
 if(k<5&&left<.085){double q=1-left/.085;*yaw+=85*q*q;}      // turns side on, and the next one comes out the other side
 *sc=(k==0||k==3?0:.45)+(k==0||k==3?1:.55)*(1-exp(-u*15)*cos(u*24));*sq=.20*exp(-u*9)*sin(u*30);*tilt=0;
 if(k==5&&left<.13){double q=1-left/.13;*sc*=1+.35*q-1.35*q*q*q*q;}
 return 1;}
static float pc[PN][PN],pa[PN][PN],pb[PN][PN],pt[PN][PN];
static void count(double t,float O[H][W]){if(t>3.75)return;if(!gn[0])glyphs();memset(pc,0,sizeof pc);memset(pa,0,sizeof pa);int any=0;enum{NT=5};
 for(int k=0;k<NT;k++){int g;double yaw,tilt,sc,sq;double q=t+((k+.5)/NT-.5)*.011;if(q<0)q=0;if(!pose(q,&g,&yaw,&tilt,&sc,&sq)||sc<.02)continue;any=1;
  float cy=cos(yaw*M_PI/180),sy=sin(yaw*M_PI/180),ct=cos(tilt*M_PI/180),st=sin(tilt*M_PI/180),cp=cosf(.16f),sp=sinf(.16f),iw=1/(PS*sc*(1-sq)),ih=1/(PS*sc*(1+sq));
  #pragma omp parallel for schedule(dynamic,8)
  for(int y=0;y<PN;y++)for(int x=0;x<PN;x++)for(int a=0;a<4;a++){float X=(x+(a&1?.75f:.25f)-PN/2)*iw,Y=-(y+(a&2?.75f:.25f)-PN/2)*ih;if(X*X+Y*Y>3.2f)continue;
   // into the number's own space: tilt, pitch, then yaw
   #define IN(px,py,pz,ox,oy,oz) float ox,oy,oz;{float u=(px)*ct+(py)*st,v=-(px)*st+(py)*ct,w=(pz),v2=v*cp+w*sp,w2=-v*sp+w*cp;ox=u*cy-w2*sy;oy=v2;oz=u*sy+w2*cy;}
   IN(X,Y,2.f,ox,oy,oz) IN(0.f,0.f,-1.f,dx,dy,dz) float d=0,s=0;int hit=0;for(int i=0;i<48&&s<4;i++){d=ball(g,ox+dx*s,oy+dy*s,oz+dz*s);if(d<.004f){hit=1;break;}s+=d;}
   if(!hit)continue;float hx=ox+dx*s,hy=oy+dy*s,hz=oz+dz*s,e=.01f,nx=ball(g,hx+e,hy,hz)-ball(g,hx-e,hy,hz),ny=ball(g,hx,hy+e,hz)-ball(g,hx,hy-e,hz),nz=ball(g,hx,hy,hz+e)-ball(g,hx,hy,hz-e),l=1/sqrtf(nx*nx+ny*ny+nz*nz+1e-12f);nx*=l;ny*=l;nz*=l;
   // and the normal back out again
   float u=nx*cy+nz*sy,w2=-nx*sy+nz*cy,v=ny*cp-w2*sp,w=ny*sp+w2*cp,vx=u*ct-v*st,vy=u*st+v*ct;pc[y][x]+=shine(vx,vy,w)/(4*NT);pa[y][x]+=1.f/(4*NT);}
 }
 if(!any)return;
 // a soft shadow, so it reads on white silk as well
 memcpy(pb,pa,sizeof pa);for(int k=0;k<3;k++){int r=6;for(int y=0;y<PN;y++){float s=0;for(int x=-r;x<PN;x++){if(x+r<PN)s+=pb[y][x+r];if(x-r-1>=0)s-=pb[y][x-r-1];if(x>=0)pt[y][x]=s/(2*r+1);}}for(int x=0;x<PN;x++){float s=0;for(int y=-r;y<PN;y++){if(y+r<PN)s+=pt[y+r][x];if(y-r-1>=0)s-=pt[y-r-1][x];if(y>=0)pb[y][x]=s/(2*r+1);}}}
 for(int y=0;y<PN;y++)for(int x=0;x<PN;x++){int X=PX-PN/2+x,Y=PY-PN/2+y;if(X<0||Y<0||X>=W||Y>=H)continue;float s=fminf(.82f,1.5f*pb[y>5?y-5:0][x]);O[Y][X]=O[Y][X]*(1-s)*(1-pa[y][x])+pc[y][x];}}
