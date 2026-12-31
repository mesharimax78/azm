import numpy as np,struct,sys,json
from PIL import Image
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import dijkstra
from scipy.spatial import cKDTree
b=open('body_mesh.bin','rb').read();n,m,k,s=struct.unpack('<4I',b[:16]);o=16+n*6
weld=np.frombuffer(b,'<u2',m,o).astype(int);o+=m*2;idx=np.frombuffer(b,'<u2',k,o).astype(int).reshape(-1,3);o+=k*2;UV=np.frombuffer(b,'<u2',m*2,o).reshape(-1,2)/65535
P=np.frombuffer(b,'<i2',n*3,16).reshape(-1,3)/s;T=weld[idx];F=len(T)
tex=np.asarray(Image.open('/home/claude/ext/ttf/data/skins/male.jpg').convert('L')).astype(float)/255
# ---- a fine net of points on the surface (6 steps along every edge)
Q=6;bc=[(i,j,Q-i-j) for i in range(Q+1) for j in range(Q+1-i)];nb=len(bc);at={c:i for i,c in enumerate(bc)}
key=np.zeros((F,nb),np.int64);nid=n
E={};inner=[c for c in bc if min(c)>0]
eid=np.sort(np.stack([T[:,[0,1]],T[:,[1,2]],T[:,[2,0]]],1).reshape(-1,2),1);u,inv=np.unique(eid[:,0]*100000+eid[:,1],return_inverse=True);inv=inv.reshape(F,3);ne=len(u)
for c,ci in at.items():
  z=[a==0 for a in c]
  if sum(z)==2: key[:,ci]=T[:,[a for a in range(3) if c[a]==Q][0]]
  elif sum(z)==1:
    w=z.index(True);e={2:0,0:1,1:2}[w];a,bb=[(0,1),(1,2),(2,0)][e]
    lo=T[:,a]<T[:,bb];step=np.where(lo,c[bb],c[a]) # distance from the smaller-numbered end
    key[:,ci]=n+inv[:,e]*(Q-1)+step-1
  else: key[:,ci]=n+ne*(Q-1)+np.arange(F)*len(inner)+inner.index(c)
N=n+ne*(Q-1)+F*len(inner)
W=np.array(bc)/Q
X=np.zeros((N,3));L=np.ones(N)
pos=np.einsum('bi,fij->fbj',W,P[T]);X[key.ravel()]=pos.reshape(-1,3)
q=np.einsum('bi,fij->fbj',W,UV[idx]).reshape(-1,2)*2048-.5
xi=np.clip(np.floor(q).astype(int),0,2046);f=np.clip(q-xi,0,1)
lum=(tex[xi[:,1],xi[:,0]]*(1-f[:,0])+tex[xi[:,1],xi[:,0]+1]*f[:,0])*(1-f[:,1])+(tex[xi[:,1]+1,xi[:,0]]*(1-f[:,0])+tex[xi[:,1]+1,xi[:,0]+1]*f[:,0])*f[:,1]
np.minimum.at(L,key.ravel(),lum)
sub=[]
for i,j,l in bc:
  if l>0: sub.append((at[(i,j,l)],at[(i+1,j,l-1)],at[(i,j+1,l-1)]))
  if l>1: sub.append((at[(i+1,j,l-1)],at[(i+1,j+1,l-2)],at[(i,j+1,l-1)]))
sub=np.array(sub);S=key[:,sub].reshape(-1,3)
ed=np.unique(np.sort(np.concatenate([S[:,[0,1]],S[:,[1,2]],S[:,[2,0]]]),1),axis=0)
# folds: how far a point lies below the plane through its surroundings
nor=np.zeros((N,3));cr=np.cross(X[S[:,1]]-X[S[:,0]],X[S[:,2]]-X[S[:,0]])
for i in range(3): np.add.at(nor,S[:,i],cr)
nor/=np.linalg.norm(nor,axis=1)[:,None]+1e-12
d=X[ed[:,1]]-X[ed[:,0]];ln=np.linalg.norm(d,axis=1)
fold=np.maximum(0,((nor[ed[:,0]]*d).sum(1)-(nor[ed[:,1]]*d).sum(1))/(ln+1e-9))
dark=np.clip(1-L,0,1);dd=np.maximum(dark[ed[:,0]],dark[ed[:,1]])
from seeds import SEEDS,IDS,VIEW,SPLIT,ACROSS
cost=ln*(1+220*np.clip(dd-.12,0,1)**2*2.2+3*np.minimum(fold,1))
G=coo_matrix((np.r_[cost,cost],(np.r_[ed[:,0],ed[:,1]],np.r_[ed[:,1],ed[:,0]])),shape=(N,N)).tocsr()
src=[];lab=[];miss=[]
for sg in(1,-1):
  Y=X*np.array([sg,1,1]);NY=nor*np.array([sg,1,1])
  for v,(yaw,x0,x1) in VIEW.items():
    y=np.radians(yaw);right=np.array([np.cos(y),0,-np.sin(y)]);fw=np.array([np.sin(y),0,np.cos(y)])
    ok=np.nonzero((Y[:,0]>=x0)&(Y[:,0]<=x1)&((NY@fw)>.05))[0]
    U=np.c_[Y[ok]@right,Y[ok][:,1]];D=Y[ok]@fw;tree=cKDTree(U)
    for name,vv,pts in SEEDS:
      if vv!=v: continue
      pts=np.array(pts)/100;line=[]
      for a,c in zip(pts[:-1],pts[1:]):
        r=max(2,int(np.linalg.norm(c-a)/.002));line+=[a+(c-a)*t for t in np.linspace(0,1,r)]
      if len(pts)==1: line=[pts[0]]
      hit=0
      for p in line:
        c=tree.query_ball_point(p,.0035)
        if not c: continue
        c=np.array(c);best=c[D[c].argmax()];src.append(ok[best]);lab.append(IDS.index(name)+1 if name else 0);hit+=1
      if hit<len(line)*.6: miss.append((name,v,sg,hit,len(line)))
print('weak strokes',miss);src=np.array(src);lab=np.array(lab)
dist,_,so=dijkstra(G,indices=np.unique(src),min_only=True,return_predecessors=True)
m1=np.zeros(N,int);m1[src]=lab;R=m1[so]
R[dist>1.0]=0
# splits without a groove of their own: a line in the front or back view
# islands smaller than a muscle join what surrounds them
from scipy.sparse.csgraph import connected_components
for _ in range(2):
  e=R[ed[:,0]]==R[ed[:,1]];g=coo_matrix((np.ones(e.sum()),(ed[e,0],ed[e,1])),shape=(N,N));_,cc=connected_components(g,directed=False);sz=np.bincount(cc)
  small=sz[cc]<450
  for c in np.unique(cc[small]):
    z=cc==c;q=ed[(z[ed[:,0]]!=z[ed[:,1]])];o=np.where(z[q[:,0]],q[:,1],q[:,0])
    if len(o): R[z]=np.bincount(R[o]).argmax()
# smooth the outline a little
K=len(IDS)+1;A=coo_matrix((np.ones(2*len(ed)),(np.r_[ed[:,0],ed[:,1]],np.r_[ed[:,1],ed[:,0]])),shape=(N,N)).tocsr();deg=np.asarray(A.sum(1)).ravel()[:,None]
H=np.eye(K,dtype='f4')[R]
for _ in range(4): H=.5*H+.5*(A@H)/deg
# ---- the picture of numbers, laid out like the skin
Z=2048;M=np.zeros((Z,Z),'u1');PX=np.zeros((Z,Z,3),'f4');at2=np.full((Q+2,Q+2),0);
for (i_,j_,l_),c_ in at.items(): at2[i_,j_]=c_
fill=np.zeros((Z,Z),bool);uvp=UV[idx]*Z-.5
for f in range(F):
  t=uvp[f];x0,y0=np.maximum(np.floor(t.min(0)).astype(int)-1,0);x1,y1=np.minimum(np.ceil(t.max(0)).astype(int)+1,Z-1)
  gx,gy=np.meshgrid(np.arange(x0,x1+1),np.arange(y0,y1+1));e0=t[1]-t[0];e1=t[2]-t[0];de=e0[0]*e1[1]-e0[1]*e1[0]
  if abs(de)<1e-9: continue
  px=gx-t[0,0];py=gy-t[0,1];b1=(px*e1[1]-py*e1[0])/de;b2=(py*e0[0]-px*e0[1])/de;b0=1-b1-b2
  mn=np.minimum(np.minimum(b0,b1),b2);inside=mn>=-1e-6;near=(mn>-.35)&~inside&~fill[y0:y1+1,x0:x1+1]
  q=inside|near
  if not q.any(): continue
  c=np.clip(np.stack([b0[q],b1[q],b2[q]],1),0,1);c/=c.sum(1)[:,None];r=np.minimum(c*Q,Q-1e-6)
  i0=np.floor(r[:,0]).astype(int);j0=np.floor(r[:,1]).astype(int);fi=r[:,0]-i0;fj=r[:,1]-j0;up=(fi+fj>1)&(i0+j0<=Q-2);ov=i0+j0>Q-1;i0[ov]-=1;fi[ov]+=1
  A3=np.where(up[:,None],np.c_[at2[i0+1,np.minimum(j0+1,Q)],at2[i0+1,j0],at2[i0,j0+1]],np.c_[at2[i0,j0],at2[i0+1,j0],at2[i0,j0+1]])
  W3=np.where(up[:,None],np.c_[fi+fj-1,1-fj,1-fi],np.c_[1-fi-fj,fi,fj]);W3=np.clip(W3,0,1)
  kk=key[f];h=(H[kk[A3]]*W3[:,:,None]).sum(1)
  yy,xx=gy[q],gx[q];M[yy,xx]=h.argmax(1);PX[yy,xx]=c@P[T[f]]
  ii=inside[q];fill[yy[ii],xx[ii]]=True
w_=np.nonzero(M);XX=PX[w_].astype(float);RR=M[w_].astype(int)
no=lambda i:IDS.index(i)+1 if i else 0
for sg in(1,-1):
  Y=XX*np.array([sg,1,1])
  for (a,v,pts,up,dn) in SPLIT:
    y=np.radians(VIEW[v][0]);U=Y[:,0]*np.cos(y)*100;q=(RR==IDS.index(a)+1)&(Y[:,0]>=0)
    h=np.interp(U,[p[0] for p in pts],[p[1] for p in pts]);RR[q&(Y[:,1]*100>=h)]=no(up);RR[q&(Y[:,1]*100<h)]=no(dn)
  for (a,v,pts,lo,hi) in ACROSS:
    y=np.radians(VIEW[v][0]);U=(Y@np.array([np.cos(y),0,-np.sin(y)]))*100;q=(RR==no(a))&(Y[:,0]>=0)
    h=np.interp(Y[:,1]*100,[p[0] for p in pts],[p[1] for p in pts]);RR[q&(U<h)]=no(lo);RR[q&(U>=h)]=no(hi)
M[w_]=RR
print({i:int((RR==j+1).sum()) for j,i in enumerate(IDS)})
from scipy.ndimage import distance_transform_edt
have=fill|(M>0);dt,(iy,ix)=distance_transform_edt(~have,return_indices=True);M=np.where(dt<4,M[iy,ix],0).astype('u1')
np.save('mask.npy',M)
C=np.array([[205,212,220]]+[[int(255*c) for c in __import__('colorsys').hsv_to_rgb((i*0.381)%1,.75 if i%2 else .55,.95 if i%3 else .75)] for i in range(len(IDS))])
g=np.clip(tex*1.05,0,1)[...,None];Image.fromarray((C[M]*g).astype('u1')).save('seg.png')
# run lengths: number, count
fl=M.ravel();ch=np.r_[0,np.nonzero(np.diff(fl))[0]+1,len(fl)];runs=[]
for a,c in zip(ch[:-1],ch[1:]):
  l=c-a
  while l>0: r=min(l,65535);runs.append((fl[a],r));l-=r
runs=np.array(runs);out=b[:16+n*6+m*2+k*2+m*4]+struct.pack('<2I',Z,len(runs))+runs[:,1].astype('<u2').tobytes()+runs[:,0].astype('u1').tobytes()
open('body.bin','wb').write(out);print(len(runs),len(out)/1e3,'KB')
