# event list: master_clock_time port value ; port 0=addr 1=data
SR_CLK=72
ev=[]; t=1000
def w(reg,val):
    global t
    ev.append((t,0,reg)); t+=84
    ev.append((t,1,val)); t+=84
def wait(samples):
    global t; t+=samples*SR_CLK
fnum=0x16C; block=4   # ~A4-ish
for inst in range(1,16):
    w(0x30,(inst<<4)|0); w(0x10,fnum&0xff); w(0x20,0x10|(block<<1)|(fnum>>8))
    wait(12000); w(0x20,(block<<1)|(fnum>>8)); wait(4000)
# custom instrument 0 + six-channel chord, plus writes VRC7 must ignore
for r,v in enumerate([0x21,0x21,0x1a,0x05,0xf2,0xf3,0x24,0x24]): w(r,v)
w(0x0e,0x3f)                        # rhythm: ignored on VRC7
w(0x36,0x00); w(0x16,0x80); w(0x26,0x18)   # ch6 key on: silent on VRC7
fn=[0x0ac,0x0c1,0x0d8,0x101,0x120,0x157]
for c in range(6):
    w(0x30+c,(0<<4)|2); w(0x10+c,fn[c]&0xff); w(0x20+c,0x10|(3<<1)|(fn[c]>>8))
wait(20000)
for c in range(6): w(0x20+c,(3<<1)|(fn[c]>>8))
wait(6000)
open('events.txt','w').write(''.join(f'{a} {b} {c}\n' for a,b,c in ev))
print(t, len(ev))
