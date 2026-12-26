import numpy as np
from PIL import Image, ImageFilter
W,H=1920,1200
def lerp(a,b,t): return a+(b-a)*t
def hexc(h): return np.array([int(h[i:i+2],16) for i in (1,3,5)],float)
stops=[(0,'#03110f'),(.28,'#06302b'),(.5,'#0d6354'),(.66,'#4fa286'),(.78,'#f0c9a0'),(1,'#f3a57e')]
y=np.linspace(0,1,H)
sky=np.zeros((H,3))
for c in range(3): sky[:,c]=np.interp(y,[s[0] for s in stops],[hexc(s[1])[c] for s in stops])
img=np.repeat(sky[:,None,:],W,1)
yy,xx=np.mgrid[0:H,0:W].astype(float)
d=np.hypot(xx-1330,yy-850)
glow=np.exp(-(d/330)**2)[...,None]; img=lerp(img,hexc('#ffe3b8'),glow*.55)
disc=np.clip((96-d)/2,0,1)[...,None]; img=lerp(img,hexc('#fff1d2'),disc)
rng=np.random.default_rng(4)
def ridge(base,amps,seed):
    r=np.random.default_rng(seed); x=np.linspace(0,1,W); v=np.zeros(W)
    for f,a in amps: v+=a*np.sin(2*np.pi*(f*x+r.random()))
    return base+v
layers=[(905,[(.8,26),(1.9,12),(4,4)],1,'#6fb096','#3f8b76'),(960,[(.6,44),(1.6,16),(3.3,5)],2,'#2f8a72','#176253'),(1030,[(.5,58),(1.3,18)],3,'#12695a','#0a433a'),(1110,[(.45,60),(1.1,16)],9,'#0a3f37','#041d1a')]
for base,amps,seed,top,bot in layers:
    r=ridge(base,amps,seed)[None,:]
    m=np.clip(yy-r,0,1)[...,None]
    t=np.clip((yy-r)/190,0,1)[...,None]
    col=lerp(hexc(top),hexc(bot),t)
    edge=np.exp(-((yy-r)/7)**2)[...,None]*np.exp(-((xx-1330)/520)**2)[...,None]
    col=lerp(col,hexc('#ffdcb0'),edge*.6)
    img=lerp(img,col,m)
img+=rng.normal(0,1.6,(H,W,1))
Image.fromarray(np.clip(img,0,255).astype('uint8')).save('wall.png')
