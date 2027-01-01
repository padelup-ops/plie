# La musique et les bruitages du film, entièrement fabriqués ici (aucun son emprunté). 120 à la minute : un temps = 0,5 s.
import numpy as np, wave
R=48000; D=35.0; N=int(R*D); rng=np.random.default_rng(7)
L=np.zeros(N+R*4); Rr=np.zeros(N+R*4); send=np.zeros(N+R*4)
def put(x,t,g=1,pan=0,rev=0):
    i=int(t*R)
    if i<0: x=x[-i:]; i=0
    n=min(len(x),len(L)-i); L[i:i+n]+=x[:n]*g*np.cos((pan+1)*np.pi/4)*1.414; Rr[i:i+n]+=x[:n]*g*np.sin((pan+1)*np.pi/4)*1.414; send[i:i+n]+=x[:n]*g*rev
T=lambda d:np.arange(int(R*d))/R
def band(x,lo,hi):
    F=np.fft.rfft(x); f=np.fft.rfftfreq(len(x),1/R); m=1/(1+(f/max(hi,1))**6)
    if lo>0: m*=1-1/(1+(f/lo)**6)
    return np.fft.irfft(F*m,len(x))
noise=lambda d:rng.standard_normal(int(R*d))
def env(t,a,k): return np.minimum(1,t/a)*np.exp(-k*t)
m2f=lambda m:440*2**((m-69)/12)
def kick(d=.42): t=T(d); return np.sin(2*np.pi*(48*t+(170-48)/38*(1-np.exp(-38*t))))*np.exp(-7.5*t)+band(noise(d),2000,7000)*np.exp(-240*t)*.35
def clap(): t=T(.3); e=sum(np.where(t>=o,np.exp(-k*np.clip(t-o,0,9)),0) for o,k in((0,160),(.011,160),(.023,20))); return band(noise(.3),900,5200)*e*.55
def hat(d=.06,k=70): t=T(d); return band(noise(d),7500,16000)*np.exp(-k*t)*.6
def saw(f,t,n=14): return sum(np.sin(2*np.pi*f*k*t+k)/k for k in range(1,n+1) if f*k<14000)
def bass(m,d): t=T(d); f=m2f(m); return np.tanh(1.5*(np.sin(2*np.pi*f*t)+.35*saw(f,t,6)*np.exp(-5*t)))*np.minimum(1,t/.006)*np.minimum(1,(d-t)/.03)*.5
def pluck(m,d=.5,k=7): t=T(d); f=m2f(m); return sum(np.sin(2*np.pi*f*h*t)*np.exp(-k*t*(1+.55*h))/h for h in range(1,8))*np.minimum(1,t/.003)*.5
def pad(ms,d,hi=1800): t=T(d); x=sum(saw(m2f(m)*(1+c),t,10) for m in ms for c in(-.004,.004)); x=band(x,120,hi); return x*np.minimum(1,t/.25)*np.minimum(1,(d-t)/.3)*.07
def boom(d=1.4,f=42): t=T(d); return np.sin(2*np.pi*(f*t+(140-f)/20*(1-np.exp(-20*t))))*np.exp(-3.6*t)+band(noise(d),60,900)*np.exp(-14*t)*.5
def hit(): t=T(.35); return np.sin(2*np.pi*(70*t+4*(1-np.exp(-30*t))))*np.exp(-12*t)+band(noise(.35),300,4200)*np.exp(-45*t)*.5
def whoosh(d=.45,up=True,lo=300,hi=6000):
    t=T(d);x=noise(d);o=np.zeros(len(t));K=8;c=np.linspace(0,1,K)
    for i,a in enumerate(c):
        f=lo*(hi/lo)**(a if up else 1-a);o+=band(x,f*.7,f*1.5)*np.clip(1-abs(t/d-a)*K*.7,0,1)
    return o*np.sin(np.pi*t/d)**.8*.5
def riser(d): t=T(d); p=t/d; n=band(noise(d),900,9000)*p**2.4*.4; f=180*2**(2.2*p); return n+np.sin(2*np.pi*np.cumsum(f)/R)*p**2*.18
def pop(f=620): t=T(.16); return np.sin(2*np.pi*(f*t+f*.5/40*(1-np.exp(-40*t))))*np.exp(-26*t)*np.minimum(1,t/.002)*.7
def tick(k=260,f=2600): t=T(.05); return (np.sin(2*np.pi*f*t)*.5+band(noise(.05),2000,9000)*.5)*np.exp(-k*t)
def ding(ms,d=1.1): t=T(d); return sum(np.sin(2*np.pi*m2f(m)*t)*np.exp(-5*t)+.3*np.sin(2*np.pi*m2f(m)*2.76*t)*np.exp(-12*t) for m in ms)*.25
S=.5
# ---- Le problème : ré mineur, sec et pressé ----
for i in range(24):
    t=i*S
    if t<11.5: put(kick(),t,.8 if i%2==0 or t>=4 else .45)
    if 2<=t<11.5 and i%2==1: put(clap(),t,.5,rev=.12)
    for j in range(4):
        u=t+j*S/4
        if u<11.75 and (t>=2 or j%2==0): put(hat(),u,(.34,.13,.24,.13)[j]*(1 if t>=4 else .7),pan=.25 if j%2 else -.2)
prog=[38,38,38,38,34,34,36,33,38,38,34,33]
for b,root in enumerate(prog):
    for j,o in enumerate((0,0,12,0,0,12,0,10 if b%2 else 0)):
        u=b+j*.125
        if u<11.75 and (b>=1 or j in(0,4)): put(bass(root+(o if o!=10 else 0),.118),u,.42)
for i in range(46):
    u=2+i*.25
    if 4<=u<11.5: put(pluck([74,77,81,77,74,80,81,77][i%8],.28,13),u,.16,pan=.5*np.sin(i),rev=.35)
for a,ms in((0,[50,57,62]),(2,[50,57,65]),(4,[50,56,62,65]),(6,[46,53,62]),(8,[50,57,65]),(10,[45,52,61,64])): put(pad(ms,2,1100+a*130),a,.75,rev=.3)
put(riser(2.0),10,.8)
# ---- STOP : tout se tait ----
put(boom(2.0),12,1.25,rev=.5); put(hit(),12,1.1); put(band(noise(1.6),300,7000)*np.exp(-4*T(1.6))*.35,12,.6,rev=.5)
# ---- La voiture arrive : pout, pout, pout ----
u=12.9
while u<14:
    x=band(noise(.09),90,620)*np.exp(-45*T(.09))+np.sin(2*np.pi*78*T(.09))*np.exp(-40*T(.09))*.8; put(x,u,.55*(u-12.6),pan=-.8+(u-12.9)*.75); u+=.105
t=T(.26); horn=sum(saw(m2f(m),t,7) for m in(67,71))*np.minimum(1,t/.01)*np.minimum(1,(.26-t)/.03)*.11; put(horn,13.25,.55,pan=-.5,rev=.2); put(horn[:int(R*.15)]*np.linspace(1,1,int(R*.15)),13.55,.55,pan=-.3,rev=.2)
put(riser(.9),13.1,.45)
# ---- La solution : ré majeur, ouvert et joyeux ----
ch={'D':([50,57,62,66],38),'G':([55,59,62,67],43),'A':([52,57,61,64],45),'Bm':([54,59,62,66],47),'Em':([52,55,59,64],40)}
song=['D','D','G','A','Bm','G','D','A','G','A','Bm','A']  # 14 -> 26 s, un accord par seconde
def groove(t0,names,full=True):
    for b,nm in enumerate(names):
        ms,root=ch[nm]; t=t0+b; put(pad(ms,1.06,2600),t,.95,rev=.3)
        for j in(0,1): put(kick(),t+j*S,.85); put(hat(.14,26),t+j*S+.25,.34,pan=.2)
        put(clap(),t+S,.62,rev=.15)
        for j in range(8): put(hat(),t+j*.125,(.16,.08)[j%2],pan=-.25)
        for j in(0,3,6): put(bass(root-(12 if root>43 else 0),.17),t+j*.125,.5)
        put(bass(root-(12 if root>43 else 0)+12,.1),t+.625,.3)
        arp=[ms[0]+12,ms[1]+12,ms[2]+12,ms[3]+12,ms[2]+12,ms[3]+12,ms[1]+24,ms[2]+12]
        for j,m in enumerate(arp): put(pluck(m,.45,8),t+j*.125,.19,pan=.45*(-1)**j,rev=.4)
groove(14,song[:12])
mel=[(14,78),(14.25,78),(14.5,81),(15,86),(15.5,85),(15.75,81),(16,79),(16.5,83),(17,81),(17.5,76),(18,78),(18.5,83),(19,83),(20,78),(20.5,81),(21,85),(21.5,81),(22,83),(22.5,79),(23,81),(23.5,85),(24,86),(24.5,83),(25,81),(25.25,85)]
for t,m in mel: put(pluck(m,.7,4.5)+.35*pluck(m-12,.7,5),t,.3,rev=.45)
# ---- La nuit : on retient son souffle, puis la bonne flèche s'allume ----
put(pad([47,54,62,66],2.2,900),25.8,.9,rev=.5); put(pad([43,50,59,66],2.1,1300),27.8,.9,rev=.5)
for i in range(8): put(pluck([78,83,86,83][i%4],.8,4),25.9+i*.25,.17,pan=.5*(-1)**i,rev=.7)
for i in range(4): put(kick(),28+i*S,.6); put(clap(),28.25+i*S,.25*(i+1)/2,rev=.2)
for i in range(16): put(hat(),28+i*.125,.08+.02*i)
put(ding([74,78,81,86]),27.9,.75,rev=.6); put(riser(1.9),28.1,.6)
# ---- Le lever du jour ----
groove(30,['D','G','A','D'])
for t,m in[(30,86),(30.5,85),(30.75,81),(31,83),(31.5,79),(32,81),(32.5,85),(33,86),(33.25,90),(33.5,93)]: put(pluck(m,.8,4)+.35*pluck(m-12,.8,5),t,.32,rev=.45)
t=T(2.2); put(pad([50,57,62,66,69],2.2,3200)*np.exp(-1.2*t)*1.3,34,1,rev=.5); put(kick(),34,1); put(boom(1.2),34,.5); put(ding([86,90,93],1.6),34,.5,rev=.6)
# ---- Les bruitages, calés sur les mots ----
for a,g in((.06,.8),(.31,.6),(1,.8),(3.04,1.2),(3.52,.7),(3.77,.7),(4,.6),(4.25,.6),(6.1,.5),(7.6,.8),(10.14,.7),(10.28,.5),(10.58,.8),(10.74,.6),(14,1.1),(20.33,.7),(20.83,.7),(21.33,1.2),(28.02,1),(28.22,.7)): put(hit(),a,g*.55,rev=.1)
for a,d,up in((.3,.4,1),(1.72,.34,1),(2.3,.5,1),(3.74,.34,1),(3.9,.35,0),(5.8,.3,1),(9.72,.35,1),(12.58,.4,1),(13.6,.4,0),(15.72,.35,1),(15.9,.5,1),(19.75,.3,1),(19.96,.3,0),(20.46,.3,1),(20.96,.3,0),(21.95,.35,1),(22.02,.5,1),(23.74,.35,1),(24,.45,1),(25.7,.3,1),(29.72,.35,1)): put(whoosh(d,bool(up)),a,.5,pan=.3*(1 if up else -1),rev=.15)
for i in range(14): put(tick(),2+.66*(i/14)**1.6,.3)
for i in range(22): put(tick(300,1700),6.02+.6*(i/22)**2,.28)
for i in range(16): put(tick(300,1500),7.02+.46*(i/16),.3)
for a,f in((8,560),(8.25,600),(8.5,640),(9,430),(9.25,470),(9.5,820)): put(pop(f),a,.75,rev=.15)
put(pop(900),11.88,.6)
t=T(1.0); put(np.sin(2*np.pi*(700*t+500*t*t))*np.sin(np.pi*t)*.05+band(noise(1.0),3000,9000)*np.sin(np.pi*t)*.05,16.4,1,rev=.5)
for a,m in((17.3,81),(17.7,86),(18.2,74),(18.5,74),(18.75,73)): put(ding([m],.5),a,.35,rev=.3)
put(boom(.9),19,.8); put(pop(300),22.12,.4)
for a in(16.25,17.25,18.25,19.25,23,24.5,24.9,32,32.25,32.5,33): put(pop(520),a,.4,rev=.15)
put(ding([78,86],.6),20.3,.4,rev=.3); put(ding([78,86],.6),20.8,.4,rev=.3)
# ---- Salle et mixage ----
n=int(R*1.3); ir=lambda s:np.random.default_rng(s).standard_normal(n)*np.exp(-5.2*np.arange(n)/R)
def conv(x,h): k=len(x)+len(h); k=1<<(k-1).bit_length(); return np.fft.irfft(np.fft.rfft(x,k)*np.fft.rfft(h,k),k)[:len(x)]
w=band(send,250,6500); L+=conv(w,ir(1))*.035; Rr+=conv(w,ir(2))*.035
X=np.stack([L,Rr])[:,:N]; X=np.tanh(X/np.percentile(abs(X),99.7)*.95); X*=.89/abs(X).max(); f=np.ones(N); f[-int(R*.5):]=np.linspace(1,0,int(R*.5)); X*=f
w=wave.open('son.wav','wb'); w.setnchannels(2); w.setsampwidth(2); w.setframerate(R); w.writeframes((X.T*32767).astype('<i2').tobytes()); w.close()
for a,b in((0,4),(4,12),(12.5,13.5),(14,26),(26,28),(30,34)): print(a,b,'niveau',round(20*np.log10(np.sqrt((X[:,int(a*R):int(b*R)]**2).mean())),1),'dB')
