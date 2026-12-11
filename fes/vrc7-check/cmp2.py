import numpy as np
a=np.loadtxt('nuked.txt'); b=np.loadtxt('jt.txt')[:len(a)]
W=128
def env(x): n=len(x)//W; return np.sqrt((x[:n*W].reshape(n,W)**2).mean(1))
# sample-level lag from envelope of first 2 notes
lags=range(-400,400)
ea=env(a)
best=min(lags,key=lambda d: np.sum((env(np.roll(b,-d))[:250]/16 - ea[:250])**2))
print('lag samples',best)
b=np.roll(b,-best)
eb=env(b)
g=np.dot(ea,eb)/np.dot(eb,eb); print('gain',g, '1/g',1/g)
print('whole-run envelope corr',np.corrcoef(ea,eb)[0,1])
# per note: key-on index from events
ev=[tuple(map(int,l.split())) for l in open('events.txt')]
kon=[t for (t,p,v),(t0,p0,v0) in zip(ev[1:],ev[:-1]) if p==1 and p0==0 and v0 in (0x20,) and v&0x10]
koff=[t for (t,p,v),(t0,p0,v0) in zip(ev[1:],ev[:-1]) if p==1 and p0==0 and v0==0x20 and not v&0x10]
print(len(kon),len(koff))
for i,(on,off) in enumerate(zip(kon,koff)):
    s=on//72; e=off//72; r=e+4000
    x=a[s:r]; y=b[s:r]*g
    ex,ey=env(x),env(y)
    c=np.corrcoef(ex,ey)[0,1]
    # spectra in sustain
    X=np.abs(np.fft.rfft(x[1000:9000]*np.hanning(8000))); Y=np.abs(np.fft.rfft(y[1000:9000]*np.hanning(8000)))
    ss=np.dot(X,Y)/np.linalg.norm(X)/np.linalg.norm(Y)
    # release: samples from key-off until env < 10% of env at key-off
    def rel(e): 
        k=(e-s)//W; base=e_[k] if False else None
    ko=(e-s)//W
    def t10(ee):
        ref=ee[ko-1]; 
        idx=np.where(ee[ko:]<0.1*ref)[0]; return idx[0]*W if len(idx) else None
    print(f'inst {i+1:2d} env_corr {c:.3f} spec_sim {ss:.3f} rms n {x.std():.0f} j {y.std():.0f} rel10 n {t10(ex)} j {t10(ey)}')
import sys
for i in (2,11,16):
    on,off=kon[i-1],koff[i-1]; s=on//72; e=off//72
    ex,ey=env(a[s:e+4000]),env(b[s:e+4000]*g)
    step=max(1,len(ex)//24)
    print('inst',i,'n',' '.join(f'{v:4.0f}' for v in ex[::step]))
    print('inst',i,'j',' '.join(f'{v:4.0f}' for v in ey[::step]))
