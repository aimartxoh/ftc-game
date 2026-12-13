import numpy as np, wave, subprocess, os
SR=44100
def save(name, x):
    x=np.clip(x,-1,1); d=(x*32767*0.8).astype(np.int16)
    p=f'/tmp/{name}.wav'
    with wave.open(p,'wb') as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR); w.writeframes(d.tobytes())
    subprocess.run(['ffmpeg','-y','-loglevel','error','-i',p,'-c:a','libvorbis','-q:a','5',f'/home/claude/ftc-game/assets/audio/ui/{name}.ogg'])
def env(n,a=0.002,d=0.08):
    t=np.arange(n)/SR; return np.minimum(t/a,1)*np.exp(-t/d)
def tone(f,dur,d=0.08,harm=(1,0.3,0.1)):
    n=int(SR*dur); t=np.arange(n)/SR
    s=sum(h*np.sin(2*np.pi*f*(i+1)*t) for i,h in enumerate(harm))
    return s*env(n,0.002,d)
rng=np.random.default_rng(1)
# hover: tiny high tick
n=int(SR*0.04); save('hover', 0.25*tone(2400,0.04,0.012,(1,0.2))+0.05*rng.standard_normal(n)*env(n,0.001,0.006))
# click: short mechanical click (two layered ticks)
n=int(SR*0.09); c=0.5*tone(1400,0.09,0.02,(1,0.4,0.2)); o=int(SR*0.012); s2=0.3*tone(900,0.09,0.025); c[o:]+=s2[:n-o]
c+=0.15*rng.standard_normal(n)*env(n,0.0005,0.004); save('click', c)
# confirm: rising two-note chime
a=tone(880,0.18,0.12); b=tone(1320,0.3,0.18); x=np.zeros(int(SR*0.4)); x[:len(a)]+=0.5*a; o=int(SR*0.08); x[o:o+len(b)]+=0.5*b; save('confirm', x)
# coin/purchase: bright double ping + noise shimmer
a=tone(1975,0.12,0.06,(1,0.5)); b=tone(2637,0.35,0.15,(1,0.4,0.2)); x=np.zeros(int(SR*0.45)); x[:len(a)]+=0.45*a; o=int(SR*0.07); x[o:o+len(b)]+=0.45*b
n=len(x); x+=0.06*rng.standard_normal(n)*env(n,0.001,0.08)*np.sin(2*np.pi*6000*np.arange(n)/SR); save('purchase', x)
# error: low buzz
n=int(SR*0.22); t=np.arange(n)/SR; x=0.4*np.sign(np.sin(2*np.pi*140*t))*env(n,0.003,0.08); x=np.convolve(x,np.ones(30)/30,'same'); save('error', x)
# install: mechanical clunk (part snapped on)
n=int(SR*0.18); t=np.arange(n)/SR; x=0.6*np.sin(2*np.pi*(180-200*t)*t)*env(n,0.001,0.05)+0.25*rng.standard_normal(n)*env(n,0.0005,0.01); x+=0.2*tone(3200,0.18,0.02)[:n]; save('install', x)
# whoosh for screen transitions
n=int(SR*0.35); noise=rng.standard_normal(n); t=np.arange(n)/SR
w=np.sin(np.pi*t/t[-1])**2; x=np.convolve(noise,np.ones(25)/25,'same')*w*0.5; save('whoosh', x)
print(os.listdir('/home/claude/ftc-game/assets/audio/ui'))
