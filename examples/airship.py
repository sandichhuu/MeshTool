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
    size=2048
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
    rgb[:]=np.linspace([143,191,242],[255,231,225],N)[:,None,:]
    for f,c in zip(F,C):
        p=P[f]
        normal=unit(np.cross(p[1]-p[0],p[2]-p[0]))
        if normal[2]>=0:continue
        light=.77+.33*max(0,normal@[.48,.78,-.4])+.12*abs(normal[0])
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
    Image.fromarray(rgb).resize((1200,1200),Image.Resampling.LANCZOS).save(name+'-view.png')

start('airship')
ink,red,rose,cream,gold,navy,sky,white='342039','e52d50','ff6371','fff1c9','ffb037','394367','6ae1ee','ffffff'
def radius(x):
    return 1.73*sqrt(max(0,1-(x/3.56)**2))*(1-.115*x)
def hull(xs,offset,palette):
    n=48
    pts=[(x,r*cos(t*tau/n),r*sin(t*tau/n)) for x in xs for r in [radius(x)+offset] for t in range(n)]
    faces=[list(reversed(range(n))),list(range(len(pts)-n,len(pts)))]
    for j in range(len(xs)-1):
        for i in range(n):
            a,b=j*n+i,j*n+(i+1)%n
            faces.extend([[a,b,b+n],[a,b+n,a+n]])
    shape(pts,faces,palette[0])
    for i in range(2,len(faces)):
        C[i-len(faces)]=palette[((i-2)//2)%len(palette)]
hull([-3.56*cos(pi*i/40) for i in range(1,40)],0,['ffd389','ffdc96','ffdc96','ffd389'])
for x,w in [(-.78,.25),(1.04,.21),(2.47,.16)]:
    for dx in [-w/2,w/2]:
        hull([x+dx-.035,x+dx+.035],.041,['ae2545'])
    hull([x-w/2,x,x+w/2],.078,[red])
    hull([x-w/2+.025,x-w/2+.046],.082,[rose])
def oval(p,u,v,d,s,c,n=16):
    k=len(V)
    ball((0,0,0),s,c,n)
    for i in range(k,len(V)):
        x,y,z=V[i]
        V[i]=p+x*u+y*v+z*d
for side in [-1,1]:
    x=-3.18
    p=A([x,.15,side*radius(x)])
    d=unit(A([-1.23,.09,side]))
    u=unit(np.cross([0,1,0],d))
    v=np.cross(d,u)
    def eye(h,y,z,w,b,t,c):
        oval(p+u*h+v*y+d*z,u,v,d,(w,b,t),c)
    eye(0,0,0,.39,.51,.124,ink)
    eye(0,-.055,.045,.329,.424,.109,'734067')
    eye(0,-.216,.092,.258,.225,.073,'ed845d')
    eye(0,.06,.105,.255,.318,.075,ink)
    eye(-.115,.204,.18,.119,.132,.034,white)
    eye(.135,-.128,.18,.055,.058,.022,white)
    eye(.51*side,-.46,-.083,.269,.128,.07,'ff8584')
    for i in [-1,0,1]:
        eye(.51*side+.086*i,-.46,-.013,.019,.058,.011,'ffcdc0')
    eye(.04*side,.618,-.102,.165,.042,.046,'954835')
ball((-3.499,-.32,0),(.086,.235,.322),ink,24)
ball((-3.561,-.414,0),(.033,.106,.183),'ff7484',16)
for s in [-1,1]:
    tube((-3.57,-.189,.155*s),(-3.583,-.302,.14*s),.064,.006,white)
def star(x,y,z,s):
    pts=[(x+w*sin(i*pi/5),y+w*cos(i*pi/5),z+h*np.sign(z)) for h in [-.12,.12] for i in range(10) for w in [s if i%2==0 else s*.496]]
    faces=[]
    for i in range(10):
        j=(i+1)%10
        faces.extend([[20,i,j],[21,j+10,i+10],[j,i,i+10,j+10]])
    shape(pts+[(x,y,z-.12*np.sign(z)),(x,y,z+.12*np.sign(z))],[f[::-1] if z>0 else f for f in faces],cream)
for s in [-1,1]:
    tube((-3.57,-.189,.155*s),(-3.583,-.302,.14*s),.064,.006,white)
def star(x,y,z,s):
    for i in range(5):
        t=tau*i/5
        tube((x,y,z),(x+s*sin(t),y+s*cos(t),z),s*.41,.013,cream,6)
    ball((x,y,z),(s*.49,s*.49,s*.36),cream)
for s in [-1,1]:
    star(.09,.36,1.69*s,.49)
    star(.57,.79,1.39*s,.135)
    star(-.33,.87,1.54*s,.102)
ball((-.53,-1.68,0),(1.62,.63,.8),navy,24)
ball((-.53,-1.86,0),(1.55,.54,.78),red,24)
for s in [-1,1]:
    for x in [-1.44,-.85,-.26,.33]:
        z=.78*sqrt(1-((x+.53)/1.58)**2)*s
        for r,c in [(.208,gold),(.161,ink),(.13,sky)]:
            tube((x,-1.89,z),(x,-1.89,z+s*(.13-r*.45)),r,r,c,16)
        ball((x-.043,-1.836,z+.09*s),(.039,)*3,white)
def rotor(x,y,z,r):
    ball((x+.32,y,z),(.61,.32,.32),navy,16)
    tube((x-.19,y,z),(x+.04,y,z),.25,.3,gold,16)
    for i in range(4):
        a=i*pi/2+.42
        d=A([0,cos(a),sin(a)])
        p=A([x-.22,y,z])
        tube(p,p+d*r*.76,.069,.125,red)
        tube(p+d*r*.76,p+d*r*.91,.126,.113,cream)
        ball(p+d*r*.92,(.11,)*3,red)
    ball(p,(.18,.198,.198),navy,16)
    ball(p-[.112,0,0],(.116,)*3,gold)
for s in [-1,1]:
    tube((1.52,-.32,1.12*s),(1.57,-.36,2.16*s),.14,.17,navy)
    rotor(1.35,-.36,2.16*s,.9)
    tube((2.81,0,0),(3.56,1.28*s,0),.33,.19,navy)
    ball((3.6,1.23*s,0),(.65,.105,.41),red,16)
tube((1.83,.9,0),(1.83,2,0),.18,.13,navy)
rotor(1.58,2.03,0,.78)
rotor(3.85,0,0,.76)
finish('airship',-1.065,.145)
render('airship-front',-pi/2,0)
render('airship-side',-.38,.09)


