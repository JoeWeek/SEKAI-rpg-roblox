# Draws the three fire textures next to this file:  python3 make_textures.py
# (needs numpy and pillow). For another colour of fire, change SHELLS, run it,
# upload the pictures to Roblox and put the new ids in a copy of
# assets/Effects/Fire.model.json.
#
# A low-poly flame: real 3D tongues (6-sided lathes whose rings travel upward),
# nested in four shells from deep red to cream, flat shaded facet by facet.
# Everything is periodic over the loop, so the sheet loops with no seam.
import math, os, random
import numpy as np
from PIL import Image, ImageDraw

TAU = math.tau
SS = 5

def hexc(h): return np.array([int(h[i:i+2],16) for i in (0,2,4)], float)
# shell colours: (bottom, middle, tip)
SHELLS = [ # a little paler than they should look: the game's colour grading deepens them
    dict(scale=1.00, h=1.00, cols=("d9602e","de5c2e","b94a30")),
    dict(scale=0.82, h=0.83, cols=("f4853a","f58a3c","e56a34")),
    dict(scale=0.60, h=0.62, cols=("ffc052","ffc452","fba544")),
    dict(scale=0.33, h=0.40, cols=("fff6d2","fff0bc","ffdc80")),
]
LIGHT = np.array([-0.55,0.45,0.70]); LIGHT/=np.linalg.norm(LIGHT)

def ramp(cols,t):
    a,b,c=[hexc(x) for x in cols]
    t=max(0,min(1,t))
    return a+(b-a)*(t/0.45) if t<0.45 else b+(c-b)*((t-0.45)/0.55)

def profile(h):
    # fat low belly, long tapering tip
    if h<=0: return 0.42
    if h>=1: return 0
    base = 0.42+0.58*math.sin(min(h/0.26,1)*math.pi/2)
    top = 1 if h<0.26 else max(0,(1-(h-0.26)/0.74))**0.86
    return base*top

class Tongue:
    def __init__(s, rnd, x,z,R,H,sides=6,rings=8,advance=8,sway=0.12,phase=0,lean=0,wave=1,heat=1.0):
        s.heat=heat
        s.x,s.z,s.R,s.H=x,z,R,H; s.sides=sides; s.rings=rings; s.adv=advance
        s.sway=sway; s.phase=phase; s.lean=lean; s.wave=wave
        s.jr=[[rnd.uniform(0.80,1.18) for _ in range(sides)] for _ in range(advance)]
        s.ja=[[rnd.uniform(-0.24,0.24) for _ in range(sides)] for _ in range(advance)]
        s.jy=[[rnd.uniform(-0.30,0.30) for _ in range(sides)] for _ in range(advance)]
        s.shade=[[rnd.uniform(-1,1) for _ in range(sides*2)] for _ in range(advance)]
        s.rot=rnd.uniform(0,TAU)
    def height(s,t):
        return s.H*(1+0.10*math.sin(TAU*(2*t)+s.phase*1.7)+0.07*math.sin(TAU*(3*t)+s.phase))
    def spine(s,h,t):
        k=h**1.25
        w=s.wave
        dx=s.sway*k*(math.sin(TAU*(0.85*h-2*w*t)+s.phase)+0.55*math.sin(TAU*(1.5*h-3*w*t)+s.phase*2.3))
        dz=s.sway*0.7*k*math.sin(TAU*(0.8*h-2*w*t)+s.phase+1.9)
        return s.x+dx+s.lean*k, s.z+dz
    def faces(s,t,shell):
        if shell['scale']<0.5 and s.heat==0: return []
        H=s.height(t)*shell['h']*(s.heat if shell['scale']<0.5 else 1); f=(t*s.adv)
        base=math.floor(f); frac=f-base
        ringsv=[]; ids=[]
        # ring i sits at (i+frac)/rings; ids travel with the ring
        for i in range(-1,s.rings+1):
            h=(i+frac)/s.rings
            hid=(i-base)%s.adv
            ids.append(hid)
            pts=[]
            hh=max(0,min(1,h))
            cx,cz=s.spine(hh*shell['h'],t)
            puff=1+0.13*math.sin(TAU*(1.1*hh-3*t)+s.phase*1.3)
            r=s.R*shell['scale']*(s.heat if shell['scale']<0.5 else 1)*profile(hh)*puff
            foot=0.06*(1-shell['scale'])*(s.H/1.62)+0.35*(s.x*s.x)
            for k in range(s.sides):
                a=s.rot+TAU*(k+0.5*(hid%2))/s.sides+s.ja[hid][k]
                rr=r*s.jr[hid][k]
                y=hh+ (s.jy[hid][k]/s.rings if 0<h<1 else 0)
                y=max(0,min(1,y))
                pts.append(np.array([cx+rr*math.cos(a), foot+y*(H-foot)-0.10*r*(1-y)*math.cos(a)*0, cz+rr*math.sin(a)]))
            ringsv.append(pts)
        out=[]
        n=s.sides
        for i in range(len(ringsv)-1):
            A,B=ringsv[i],ringsv[i+1]; hid=ids[i]
            for k in range(n):
                k2=(k+1)%n
                if hid%2==0: tris=((A[k],A[k2],B[k]),(A[k2],B[k2],B[k]))
                else: tris=((A[k],A[k2],B[k2]),(A[k],B[k2],B[k]))
                for q,tri in enumerate(tris):
                    out.append((tri,s.shade[hid][k*2+q]))
        return out

class Shard:
    """A chip that breaks off a tip, rises and shrinks away."""
    def __init__(s,rnd,x,y0,y1,size,start,life,drift,shell):
        s.x,s.y0,s.y1,s.size,s.start,s.life,s.drift,s.shell=x,y0,y1,size,start,life,drift,shell
        s.a=rnd.uniform(0,TAU); s.spin=rnd.choice((-1,1))*rnd.uniform(0.25,0.6)
        s.w=[rnd.uniform(0.75,1.2) for _ in range(4)]
    def faces(s,t):
        u=((t-s.start)%1)/s.life
        if u>=1: return []
        r=s.size*math.sin(math.pi*min(1,u*0.72+0.22))**1.1*(1-u)**0.35
        y=s.y0+(s.y1-s.y0)*(u**0.85); x=s.x+s.drift*u
        a=s.a+s.spin*TAU*u*0.5
        ring=[np.array([x+r*0.62*s.w[k]*math.cos(a+TAU*k/4),y,r*0.62*s.w[k]*math.sin(a+TAU*k/4)]) for k in range(4)]
        top=np.array([x+0.25*r*math.sin(a),y+r*1.75,0]); bot=np.array([x,y-r*0.95,0])
        out=[]
        for k in range(4):
            out.append(((ring[k],ring[(k+1)%4],top),(k%3-1)*0.8)); out.append(((ring[(k+1)%4],ring[k],bot),(k%2)-0.4))
        return out

def shade(tri,j,cols,hn,amt=1.0):
    a,b,c=tri
    n=np.cross(b-a,c-a); L=np.linalg.norm(n)
    if L<1e-9: return None
    n=n/L
    if n[2]<0: n=-n
    d=float(n@LIGHT)
    col=ramp(cols,hn)
    k=amt*(0.42*(d-0.58)+0.09*j)
    # darker facets go warmer, not greyer
    w=np.array([0.55,1.0,1.5]) if k<0 else np.array([0.8,1.0,0.9])
    return np.clip(col*(1+k*w),0,255)

def draw_faces(img,faces,px,ox,oy):
    d=ImageDraw.Draw(img)
    faces.sort(key=lambda f:f[2])
    for tri,col,_ in faces:
        p=[(ox+v[0]*px, oy-v[1]*px) for v in tri]
        c=tuple(int(x) for x in col)+(255,)
        d.polygon(p,fill=c,outline=c)

def finish(img,w,h):
    a=np.asarray(img).astype(np.float32)
    H,W=a.shape[:2]; k=H//h
    al=a[...,3:]/255; rgb=a[...,:3]*al
    rgb=rgb.reshape(h,k,w,k,3).mean((1,3)); al=al.reshape(h,k,w,k,1).mean((1,3))
    return rgb,al

def bleed(rgb_p,al):
    """un-premultiply and push colour out under the clear pixels, so edges never go dark"""
    acc=rgb_p.copy(); wa=al.copy()
    out=np.where(al>1e-3, rgb_p/np.maximum(al,1e-3),0); done=al[...,0]>1e-3
    lev=[(rgb_p,al)]
    # pyramid fill
    r,a=rgb_p,al
    while min(r.shape[:2])>1:
        h,w=r.shape[0]//2*2,r.shape[1]//2*2
        r=r[:h,:w].reshape(h//2,2,w//2,2,3).mean((1,3)); a=a[:h,:w].reshape(h//2,2,w//2,2,1).mean((1,3))
        lev.append((r,a))
    fill=np.zeros_like(rgb_p); have=np.zeros(al.shape[:2],bool)
    for i,(r,a) in enumerate(lev):
        s=2**i
        c=np.where(a>1e-3,r/np.maximum(a,1e-3),0); m=a[...,0]>1e-3
        C=np.kron(c,np.ones((s,s,1)))[:rgb_p.shape[0],:rgb_p.shape[1]]; M=np.kron(m,np.ones((s,s)))[:rgb_p.shape[0],:rgb_p.shape[1]]>0
        take=M&~have[:M.shape[0],:M.shape[1]]
        fill[:M.shape[0],:M.shape[1]][take]=C[take]; have[:M.shape[0],:M.shape[1]]|=take
    return np.dstack([fill,al*255]).clip(0,255).astype(np.uint8)

def body_scene(seed):
    rnd=random.Random(seed)
    T=[ # back to front
      Tongue(rnd,-0.17,-0.10,0.17,1.02,sides=5,rings=5,advance=8,sway=0.085,phase=1.2,lean=-0.10,heat=0.75),
      Tongue(rnd, 0.19,-0.08,0.16,1.16,sides=5,rings=5,advance=8,sway=0.085,phase=3.1,lean=0.10,heat=0.75),
      Tongue(rnd, 0.00, 0.00,0.275,1.62,sides=6,rings=6,advance=8,sway=0.115,phase=0.0,heat=1.25),
      Tongue(rnd,-0.24, 0.10,0.125,0.66,sides=5,rings=4,advance=7,sway=0.06,phase=4.4,lean=-0.06,heat=0.0),
      Tongue(rnd, 0.23, 0.12,0.13,0.74,sides=5,rings=4,advance=7,sway=0.06,phase=5.6,lean=0.05,heat=0.0),
    ]
    Sh=[Shard(rnd,0.05,1.25,1.86,0.085,0.02,0.36,0.10,0),Shard(rnd,-0.12,1.05,1.70,0.070,0.30,0.34,-0.12,0),
        Shard(rnd,0.17,1.00,1.62,0.075,0.52,0.36,0.10,0),Shard(rnd,-0.02,1.30,1.86,0.065,0.70,0.32,-0.10,0),
        Shard(rnd,-0.27,0.75,1.35,0.055,0.10,0.34,-0.06,0),Shard(rnd,0.30,0.70,1.25,0.055,0.80,0.34,0.05,0)]
    return T,Sh

def body_frame(scene,t,w,h):
    T,Sh=scene
    W,H=w*SS,h*SS; px=W/1.0*0.94; oy=H-6*SS; ox=W/2
    img=Image.new('RGBA',(W,H),(0,0,0,0))
    for si,shell in enumerate(SHELLS):
        fs=[]
        for T_ in T:
            Hh=T_.H
            for tri,j in T_.faces(t,shell):
                y=sum(v[1] for v in tri)/3
                hn=y/(1.62*shell['h'])*0.55+0.45*y/(Hh*shell['h'])
                c=shade(tri,j,shell['cols'],hn)
                if c is not None:
                    f=max(0,1-y/0.13)**1.5*0.85
                    c=c+(hexc('ffcf6a')-c)*f if si<3 else c
                    fs.append((tri,c,sum(v[2] for v in tri)))
        if si==0:
            for s in Sh:
                for tri,j in s.faces(t):
                    c=shade(tri,j,("f0773a","f0773a","d9582e"),0.6)
                    if c is not None: fs.append((tri,c,sum(v[2] for v in tri)+5))
        draw_faces(img,fs,px,ox,oy)
    rgb,al=finish(img,w,h)
    yy=(np.arange(h)[::-1]-6)/ (0.94*w)  # height above the coals
    k=np.clip(yy/0.075,0,1)[:,None,None]; k=k*k*(3-2*k)
    return rgb*k,al*k

def sheet(frames,cols,rows,w,h):
    out=np.zeros((rows*h,cols*w,4),np.uint8)
    for i,(r,a) in enumerate(frames):
        y,x=divmod(i,cols); out[y*h:(y+1)*h,x*w:(x+1)*w]=bleed(r,a)
    return Image.fromarray(out,'RGBA')

def smooth(a,b,x): x=max(0,min(1,(x-a)/(b-a))); return x*x*(3-2*x)

class Lick:
    """one tongue of fire: swells, stretches, lets go of the ground, breaks into chips"""
    def __init__(s,seed,sides=6,rings=6):
        r=random.Random(seed); s.sides=sides; s.rings=rings
        s.jr=[[r.uniform(0.8,1.2) for _ in range(sides)] for _ in range(rings+1)]
        s.ja=[[r.uniform(-.25,.25) for _ in range(sides)] for _ in range(rings+1)]
        s.sh=[[r.uniform(-1,1) for _ in range(sides*2)] for _ in range(rings+1)]
        s.ph=r.uniform(0,TAU); s.rot=r.uniform(0,TAU); s.r=r
        s.chips=[Shard(r,x,y0,y1,sz,0,1,dr,0) for x,y0,y1,sz,dr in((0.02,.66,.93,.075,.05),(-.05,.55,.86,.055,-.09),(.07,.60,.90,.05,.10))]
    def faces(s,u,shell,si):
        # hotter shells die sooner
        end=(1.0,0.86,0.70,0.52)[si]
        v=u/end
        if v>=1: return []
        grow=smooth(-0.22,0.30,u)
        lo=0.02+0.62*smooth(0.38,1.0,u)*1.0; hi=0.10+0.80*smooth(-0.15,0.72,u)
        hi=min(hi,0.92); hi=hi-(hi-lo)*0.62*smooth(0.62,1.0,u)
        L=(hi-lo)*(1 if si==0 else shell['h']**0.8)
        if L<=0.01: return []
        lo2=lo+0.03*si*0.5
        R=0.27*grow*(1-smooth(0.55,1.0,u))**0.8*(1-smooth(0.55,1.0,v))*shell['scale']
        if R<0.012: return []
        rings=[]
        for i in range(s.rings+1):
            h=i/s.rings
            loose=smooth(0.35,0.7,u) # the foot pinches to a point as it lifts
            p=profile(h)*(1-loose)+loose*math.sin(math.pi*min(1,h/0.62*0.5) if h<0.31 else math.pi*(0.25+0.25*(h-0.31)/0.69+0.5*(h-0.31)/0.69))**1.0
            p=max(0,p)
            if i==s.rings: p=0
            if i==0: p=p*(1-loose)
            y=lo2+L*h; k=max(0,h)**1.2
            cx=0.075*k*math.sin(TAU*(0.8*h-1.1*u)+s.ph)*(0.6+u)+0.02*math.sin(TAU*u+s.ph)
            pts=[]
            for q in range(s.sides):
                a=s.rot+TAU*(q+0.5*(i%2))/s.sides+s.ja[i][q]
                rr=R*p*s.jr[i][q]
                pts.append(np.array([cx+rr*math.cos(a),y,rr*math.sin(a)]))
            rings.append(pts)
        out=[]
        for i in range(s.rings):
            A,B=rings[i],rings[i+1]
            for k in range(s.sides):
                k2=(k+1)%s.sides
                tr=((A[k],A[k2],B[k]),(A[k2],B[k2],B[k])) if i%2==0 else ((A[k],A[k2],B[k2]),(A[k],B[k2],B[k]))
                for q,x in enumerate(tr): out.append((x,s.sh[i][k*2+q]))
        return out

def lick_frame(l,u,w):
    W=w*SS; px=W*0.94; img=Image.new('RGBA',(W,W),(0,0,0,0))
    cool=smooth(0.45,1,u)
    ys=[v[1] for tri,_ in l.faces(u,SHELLS[0],0) for v in tri]
    lo,hi=(min(ys),max(ys)) if ys else (0,1)
    for si,shell in enumerate(SHELLS):
        fs=[]
        for tri,j in l.faces(u,shell,si):
            y=sum(v[1] for v in tri)/3
            c=shade(tri,j,shell['cols'],min(1,y*0.75/shell['h']+0.35*cool))
            if c is None: continue
            if si<3: # no dark rim at the foot, or it reads as a drop in front of the fire
                f=max(0,1-(y-lo)/(0.42*(hi-lo)))**0.8*0.95*(1-0.45*cool)
                c=c+(hexc('ffcf6a')-c)*f
            fs.append((tri,c,sum(v[2] for v in tri)))
        if si==0 and u>0.62:
            v=(u-0.62)/0.38
            for s in l.chips:
                for tri,j in s.faces(v*0.98):
                    c=shade(tri,j,("f0773a","f0773a","d9582e"),0.6)
                    if c is not None: fs.append((tri,c,9))
        draw_faces(img,fs,px,W/2,W-4*SS)
    rgb,al=finish(img,w,w)
    yy=(np.arange(w)[::-1]-4)/(0.94*w)-lo # the foot fades into the flames behind it
    k=np.clip(yy/(0.30*(hi-lo)*(1-0.6*cool)+1e-6),0,1)[:,None,None]; k=k*k*(3-2*k)
    return rgb*k,al*k

def ember_frame(i,n,w,seed=2):
    W=w*8; img=Image.new('RGBA',(W,W),(0,0,0,0)); r=random.Random(seed)
    ws=[r.uniform(.8,1.2) for _ in range(4)]
    t=i/n; a=TAU*t; b=TAU*t
    P=[np.array([0.24*ws[k]*math.cos(TAU*k/4),0,0.24*ws[k]*math.sin(TAU*k/4)]) for k in range(4)]+[np.array([0,.40,0]),np.array([0,-.30,0])]
    ca,sa=math.cos(a),math.sin(a); tl=0.55; cb,sb=math.cos(b),math.sin(b)
    Rz=np.array([[cb,-sb,0],[sb,cb,0],[0,0,1]]); Ry=np.array([[ca,0,sa],[0,1,0],[-sa,0,ca]])
    P=[Rz@(Ry@p) for p in P]
    fs=[]
    for k in range(4):
        for top in(4,5):
            tri=(P[k],P[(k+1)%4],P[top])
            nn=np.cross(tri[1]-tri[0],tri[2]-tri[0]); 
            c=shade(tri,(k%2)*1.2-0.6,("ffc060","ffae50","ff9c44"),0.5,1.6)
            fs.append((tri,c,sum(v[2] for v in tri)))
    draw_faces(img,fs,W*0.95,W/2,W/2)
    return finish(img,w,w)

def save(fr,cols,rows,w,h,name):
    here=os.path.dirname(os.path.abspath(__file__))
    sheet(fr,cols,rows,w,h).save(f'{here}/{name}_{cols}x{rows}.png')
if __name__=='__main__':
    sc=body_scene(4); save([body_frame(sc,i/32,128,256) for i in range(32)],8,4,128,256,'body')
    l=Lick(3); save([lick_frame(l,i/15.2,128) for i in range(16)],4,4,128,128,'lick')
    save([ember_frame(i,16,64) for i in range(16)],4,4,64,64,'ember')
