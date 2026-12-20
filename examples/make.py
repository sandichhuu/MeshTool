from math import *
import numpy as np, json, subprocess, random
from PIL import Image,ImageDraw
A=np.array
def run(*args):
    r=subprocess.run(['../release/meshtool.exe',args[0],file,*args[1:]],capture_output=True,text=True)
    print((r.stdout+r.stderr)[:300])
    r.check_returncode()
def start(name):
    global file,m,V,F,C
    file=name+'.mesh'
    run('new','--force')
    m=json.load(open(file))
    V,F,C=[],[],[]
def shape(points,faces,c):
    n=len(V)
    V.extend(points)
    for f in faces:
        F.append([n+i for i in f])
        C.append(c)
def box(p,s,c):
    shape([A(p)+A(s)*[x,y,z] for x in [-.5,.5] for y in [-.5,.5] for z in [-.5,.5]],[(0,1,3,2),(4,6,7,5),(0,4,5,1),(2,3,7,6),(0,2,6,4),(1,5,7,3)],c)
def unit(v):return v/np.linalg.norm(v)
def tube(a,b,r,t,c,n=8):
    d=unit(A(b)-a)
    u=unit(np.cross(d,[0,1,0] if abs(d[1])<.95 else [1,0,0]))
    v=np.cross(d,u)
    shape([A(p)+w*(u*cos(i*tau/n)+v*sin(i*tau/n)) for p,w in [(a,r),(b,t)] for i in range(n)],[list(reversed(range(n))),list(range(n,2*n))]+[[i,(i+1)%n,(i+1)%n+n,i+n] for i in range(n)],c)
def ball(p,s,c,n=10):
    k=n//2
    pts=[A(p)+A(s)*[cos(i*tau/n)*sin(j*pi/k),-cos(j*pi/k),sin(i*tau/n)*sin(j*pi/k)] for j in range(1,k) for i in range(n)]
    faces=[]
    for i in range(n):
        a,b=i,(i+1)%n
        faces.append([len(pts),a,b])
        for j in range(k-2):
            faces.extend([[a,a+n,b],[b,a+n,b+n]])
            a,b=a+n,b+n
        faces.append([len(pts)+1,b,a])
    shape(pts+[A(p)+A(s)*[0,y,0] for y in (-1,1)],faces,c)
def finish(name,angle,elev):
    size=1024
    im=Image.new('RGB',(size,size))
    draw=ImageDraw.Draw(im)
    step=size//ceil(sqrt(len(F)))
    for i,(f,c) in enumerate(zip(F,C)):
        x,y=i%(size//step)*step,i//(size//step)*step
        draw.rectangle((x,y,x+step-1,y+step-1),'#'+c)
        uv=[[(x+step*(.5+.32*cos(t*tau/len(f))))/size,(y+step*(.5+.32*sin(t*tau/len(f))))/size] for t in range(len(f))]
        m['faces'].append(dict(id=i+1,vertices=[j+1 for j in f],uv=uv))
    im.save(name+'.png')
    m.update(vertices=[dict(id=i+1,position=list(map(float,v))) for i,v in enumerate(V)],nextVertex=len(V)+1,nextFace=len(F)+1,size=size,padding=1,layoutRevision=1,texture=name+'.png')
    json.dump(m,open(file,'w'),separators=(',',':'))
    run('validate','--textured')
    run('export','--out',name+'.glb','--textured','--force')
    render(name,angle,elev)
def render(name,a,e):
    R=A([[cos(a),0,-sin(a)],[sin(a)*sin(e),-cos(e),cos(a)*sin(e)],[sin(a)*cos(e),sin(e),cos(a)*cos(e)]])
    P=A(V)@R.T
    N=1600
    P=(P-(P.max(0)+P.min(0))/2)*(.86*N/max(np.ptp(P,0)[:2]))+N/2
    z=np.full((N,N),-1e9)
    rgb=np.zeros((N,N,3),dtype=np.uint8)
    rgb[:]=np.linspace([24,29,53],[57,74,97],N)[:,None,:]
    for f,c in zip(F,C):
        p=P[f]
        normal=unit(np.cross(p[1]-p[0],p[2]-p[0]))
        if normal[2]>=0:continue
        light=.63+.47*max(0,normal@[.48,.78,-.4])+.12*abs(normal[0])
        color=np.clip(A(list(bytes.fromhex(c)))*light,0,255)
        for j in range(1,len(p)-1):
            q=p[[0,j,j+1]]
            x,y=q.min(0)[:2].astype(int)
            X,Y=q.max(0)[:2].astype(int)+1
            h,w=np.ogrid[y:Y,x:X]
            u,v=q[1:]-q[0]
            dx,dy=w-q[0,0],h-q[0,1]
            det=u[0]*v[1]-u[1]*v[0]
            if abs(det)<1e-8:continue
            l,r=(dx*v[1]-dy*v[0])/det,(dy*u[0]-dx*u[1])/det
            depth=q[0,2]+l*u[2]+r*v[2]
            sub=z[y:Y,x:X]
            mask=(l>=0)&(r>=0)&(l+r<=1)&(depth>sub)
            sub[mask]=depth[mask]
            rgb[y:Y,x:X][mask]=color
    Image.fromarray(rgb).resize((900,900),Image.Resampling.LANCZOS).save(name+'-view.png')
green,olive,ink,gold,brown,red,bone='87bc50','568837','231d32','ffb831','653741','ce3937','fff0c2'
start('goblin')
for i in (-1,1):
    x=.39*i
    tube((x,.3,0),(x,1.2,0),.23,.31,'453251')
    ball((x,.24,.11),(.35,.26,.46),brown)
    tube((x,.38,0),(x,.54,0),.32,.32,'a45a34')
    tube((i*.53,1.81,0),(i*.98,1.12,.24),.26,.18,green)
    tube((i*.84,1.34,.17),(i*.95,1.17,.23),.225,.22,brown)
    ball((i,1.06,.27),(.24,.27,.25),green)
    tube((i*.76,2.88,0),(i*1.78,3.6,-.12),.44,.015,green,5)
    tube((i*.91,2.97,.22),(i*1.59,3.47,.01),.235,.012,'d77754',5)
tube((0,.83,0),(0,1.86,0),.75,.53,'22727a')
tube((0,1.13,0),(0,1.36,0),.72,.68,brown,12)
box((0,1.24,.7),(.34,.28,.09),gold)
box((0,1.24,.76),(.17,.12,.05),brown)
ball((0,1.96,0),(.79,.33,.73),red)
ball((0,2.91,0),(1.11,.99,.88),green,14)
ball((0,2.45,.41),(.81,.46,.57),green,12)
for i in (-1,1):
    ball((i*.45,2.96,.745),(.33,.29,.125),ink)
    ball((i*.45,2.96,.78),(.29,.245,.13),'ffda52')
    ball((i*.39,2.94,.9),(.09,.165,.04),ink)
    ball((i*.36,3,.941),(.037,)*3,bone,8)
    tube((i*.09,3.06,.91),(i*.88,3.37,.59),.145,.065,olive)
    tube((0,2.39,.98),(i*.53,2.48,.854),.032,.032,ink)
    tube((i*.45,2.35,.9),(i*.5,2.66,.95),.09,.009,bone)
ball((0,2.71,.94),(.25,.22,.26),olive)
for i in range(12):
    t=i*tau/12
    ball((1.23+.136*cos(t),2.84+.17*sin(t),.17),(.05,)*3,gold,6)
tube((-.67,.17,.35),(-1.59,2.38,.18),.07,.07,'a96538')
tube((-1.52,2.22,.18),(-1.59,2.39,.17),.16,.16,gold)
tube((-1.58,2.36,.17),(-1.89,3.03,.13),.17,.009,'c5e6ed',5)
finish('goblin',.29,.13)
start('island')
random.seed(13)
pick=random.choice
for x in range(-5,6):
    for z in range(-5,6):
        d=hypot(x,z)
        if d>5+random.random()*.7:continue
        for h in range(1+int((5.8-d)*1.23+random.random())):
            c=pick(['84c34c','9dd34d','69b244']) if h==0 else pick(['854735','aa6140','bd7648']) if h<3 else pick(['59607a','777c90','484b65'])
            box((x,-h,z),[.99]*3,c)
        if x>=2 and z>=-3 and x<=3 and z<5:box((x,.53,z),(.99,.12,.99),'32c8ed')
        elif random.random()<.24:
            box((x,.76,z),(.1,.55,.1),olive)
            box((x,1.05,z),(.32,)*3,pick([red,bone,gold]))
for h in range(8):
    box((2,.1-h,5),(.99,.99,.99),pick(['3accec','42adf4','62defc']))
    if h>3:box((2+random.uniform(-1,1),-h,5.8),(.28,)*3,'a8ffff')
for h in range(5):box((-2,1+h,-1),(.98,)*3,brown)
for h,r in [(4,2),(5,2),(6,1),(7,1)]:
    for x in range(-r,r+1):
        for z in range(-r,r+1):
            if x==z==0 and h<6 or x*x+z*z>r*r+1:continue
            box((x-2,h,z-1),(.99,)*3,pick(['239660','45b34d','359942','67bd42']))
for p in [(-5,-4,2),(6,-2,0),(-3,-6,3),(4,-5,-1)]:
    box(p,(.87,)*3,'828299')
finish('island',.64,.43)
start('dragon')
jade,sea='12978f','08536a'
for j in range(47):
    t=pi-j*.183
    r=2.98-.046*j
    w=.85-.014*j
    x,z=r*cos(t),r*sin(t)
    y=.82+1.92*exp(-j*.34)
    ball((x,y,z),(w,)*3,jade if j%3 else '19ada0')
    tube((x,y+w*.67,z),(x+.38*sin(t),y+w*1.63,z-.38*cos(t)),w*.245,.012,gold,6)
    if j%2==0:
        ball((x+cos(t)*w*.88,y,z+sin(t)*w*.88),(.15,)*3,sea,8)
ball((-2.72,3.34,.05),(1.12,.95,.98),jade,14)
ball((-1.64,3.26,.05),(.95,.48,.67),'30b4a5')
tube((-2.53,2.96,.05),(-1.09,2.51,.05),.42,.29,jade)
for i in (-1,1):
    tube((-3,3.93,.53*i),(-3.82,4.57,.74*i),.28,.15,gold)
    tube((-3.82,4.57,.74*i),(-4.1,5.17,.85*i),.155,.01,bone)
    for j in range(3):
        tube((-3.18,3.59-j*.34,.62*i),(-4.36+j*.2,3.91-j*.64,i),.29,.01,sea,5)
    ball((-2.3,3.61,.84*i),(.35,.31,.14),ink)
    ball((-2.27,3.61,.87*i),(.285,.25,.14),gold)
    ball((-2.18,3.6,.994*i),(.064,.19,.04),ink)
    tube((-2,3.74,.97*i),(-3.08,4.13,.75*i),.125,.19,sea)
    ball((-1.12,3.55,.36*i),(.14,.085,.112),sea)
    for j in range(3):
        x=-1.21-j*.31
        tube((x,3.05,.44*i),(x+.04,2.78,.44*i),.095,.009,bone,6)
for j in range(11):
    a=j*tau/11
    p=(-1,2.86,.05)
    for k in range(1,6):
        q=(-1+k*(.98+.21*sin(3*a)),2.86+k*.21*sin(a)+.14*sin(2*k+a)+max(0,k-3)**2*.18,.05+k*.17*cos(a))
        tube(p,q,[.13,.22,.37,.4,.23][k-1],[.22,.37,.4,.23,.01][k-1],['ff6a13','ff8b11','ff5715','ec3515','ff6418'][k-1])
        p=q
for j in range(4):
    tube((-.85,2.87,.26),(2.4+j*.49,2.37+j*.51,1.24),.23+j*.045,.012,'ffda36')
for j in range(17):
    ball((random.uniform(2,5),random.uniform(3.8,5.25),random.random()),(.07,.115,.07),gold,6)
finish('dragon',.13,.34)

