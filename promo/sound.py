"""original score + effects for the promo, synthesised from nothing. 120 bpm, a cut every 2s."""
import sys, numpy as np, wave
SR=48000; D=31; N=SR*D; rng=np.random.default_rng(19)
mus=np.zeros((N,2)); fx=np.zeros((N,2)); duck=np.ones(N)
def add(b,s,at,g=1,pan=0):
    i=int(at*SR); s=s[:max(0,N-i)]; b[i:i+len(s),0]+=s*g*(1-max(0,pan)); b[i:i+len(s),1]+=s*g*(1+min(0,pan))
T=lambda d:np.arange(int(d*SR))/SR
def lp(x,fc):
    X=np.fft.rfft(x); f=np.fft.rfftfreq(len(x),1/SR); return np.fft.irfft(X/(1+(f/fc)**4),len(x))
def hp(x,fc): return x-lp(x,fc)
def kick():
    t=T(.32); return np.tanh(2*np.sin(2*np.pi*(46*t+8*(1-np.exp(-t*32))/1.6))*np.exp(-t*9))
def clap():
    t=T(.22); e=sum(np.exp(-np.clip(t-d,0,9)*(130 if d<.02 else 22))*(t>=d) for d in(0,.011,.022)); return hp(rng.normal(size=len(t)),1300)*e*.35
def hat(d=30):
    t=T(.12); return hp(rng.normal(size=len(t)),8000)*np.exp(-t*d*1.6)
def saw(f,d,fc,a=.004,dec=5):
    t=T(d); x=sum(2*((f*m*t+p)%1)-1 for m,p in((1,0),(1.006,.3),(.994,.7)))/3
    return lp(x,fc)*np.minimum(1,t/a)*np.exp(-t*dec)*np.minimum(1,(d-t)/.01)
def click(p=1):
    t=T(.06); return hp(rng.normal(size=len(t)),2200)*np.exp(-t*160)*.5+np.sin(2*np.pi*240*p*t)*np.exp(-t*90)*.6
def whoosh(d=.4):
    t=T(d); n=rng.normal(size=len(t)); k=(t/d)**2; return (lp(n,900)*(1-k)+hp(n,2500)*k*.5)*np.sin(np.pi*np.clip(t/d,0,1)**1.8)
def boom():
    t=T(1.6); return np.tanh(1.6*np.sin(2*np.pi*(36*t+14*(1-np.exp(-t*9))/2))*np.exp(-t*2.6))
hz=lambda m:440*2**((m-69)/12)
roots=[33,33,29,31]                       # a a f g
chord={33:[57,60,64,67],29:[57,60,65,67],31:[55,59,62,69]}
def hit(at):
    add(mus,kick(),at,.85); i=int(at*SR); n=int(.24*SR); duck[i:i+n]=np.minimum(duck[i:i+n],np.linspace(.25,1,n)[:max(0,N-i)])
# hook: a ticking half-beat, then a riser
for k in range(12): add(mus,hat(45),k*.25,.10)
for k in range(0,6): add(mus,saw(hz(33),.4,260),k*.5,.35)
t=T(1.2); add(mus,hp(rng.normal(size=len(t)),1500)*(t/1.2)**3,2.75,.16)
# groove 4..28
for b in range(48):
    at=4+b*.5; bar=int((at-4)//2); r=roots[bar%4]; full=at>=6
    hit(at)
    if b%2: add(mus,clap(),at,.55)
    for q in range(4):
        add(mus,hat(18 if q==2 else 50),at+q*.125,.17 if q==2 else .07,.25 if q%2 else -.25)
    for q,(o,g) in enumerate(((0,.0),(0,.5),(12,.38),(0,.5))):
        if g: add(mus,saw(hz(r+o),.13,420+240*(bar%2)),at+q*.125,g*1.1)
for bar in range(12):
    r=roots[bar%4]; at=4+bar*2
    t=T(2); pad=sum(saw(hz(m),2,900+80*bar,.05,.25) for m in chord[r])/4; add(mus,pad,at,.30)
    if bar>=1:
        seq=[0,2,1,3,2,0,3,1]; 
        for i,s in enumerate(seq):
            f=hz(chord[r][s]+12); tt=T(.4); p=(np.sin(2*np.pi*f*tt)+.35*np.sin(4*np.pi*f*tt))*np.exp(-tt*11)
            for e in range(3): add(mus,p,at+i*.25+e*.1875,.13*.45**e,(-1)**(i+e)*.45)
mus*=np.where(np.arange(N)/SR<4,1,duck)[:,None]
i=int(28*SR); mus[i:]=0
hit(28); add(mus,saw(hz(33),2.6,500,dec=1.4),28,.7)                                              # land on the root and let it ring
add(mus,sum(saw(hz(m),3,1500,.01,1.1) for m in (57,60,64,69))/4,28,.55)
# effects
for k in range(5): add(fx,click(.8+k*.1),k*.25,.75)
for k in range(5): add(fx,whoosh(.16),2.05+k*.1,.22,(-1)**k*.4)
add(fx,whoosh(.5),2.6,.5)
add(fx,boom(),4,.75)
for c in range(6,28,2): add(fx,whoosh(.3),c-.22,.3)
add(fx,click(.6),6.75,1.1); add(fx,click(.45),7,1.3)
for k in range(24): add(fx,click(1.5+rng.random()*.5),8.25+k*.075+rng.random()*.02,.22,rng.uniform(-.3,.3))
def ding(f,at,g):
    tt=T(.9); add(fx,(np.sin(2*np.pi*f*tt)+.4*np.sin(2*np.pi*f*2.01*tt))*np.exp(-tt*6),at,g)
ding(880,11.05,.16); ding(1318.5,11.15,.16)
t=T(2); add(fx,hp(rng.normal(size=len(t)),3000)*np.minimum(1,t/.2)*np.minimum(1,(2-t)/.1),18,.05)
for k in range(30): add(fx,click(3+rng.random()*3),18+rng.random()*1.9,.07,rng.uniform(-.6,.6))
add(fx,click(.7),20.7,.7)
for k in range(5): add(fx,click(1.1+k*.1),22.1+k*.125,.45)
add(fx,boom(),28,.7); add(fx,click(1),28.75,.7)
m=np.tanh((mus*.62+fx*.75)*1.15); m[-SR//2:]*=np.linspace(1,0,SR//2)[:,None]; m/=abs(m).max()/.89
wave_=wave.open(sys.argv[1],'wb'); wave_.setnchannels(2); wave_.setsampwidth(2); wave_.setframerate(SR); wave_.writeframes((m*32767).astype('<i2').tobytes())
