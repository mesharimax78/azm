# Static body for the muscle map: the library's rest body with one muscle number per triangle.
import sys,json,struct,numpy as np
sys.path.insert(0,'/home/claude/ext/ttf/motions')
from rig import Rig
D='/home/claude/ext/ttf/data/'
R=Rig('body-palm-flat-male')
c=json.load(open(D+'catalog.json'));F=len(R.tri);votes={}
for x in c:
  b=open(f'{D}clips/{x["id"]}-male.bin','rb').read();n=struct.unpack('<I',b[4:8])[0];h=json.loads(b[8:n]);o,l=h['layout']['faces']
  f=np.frombuffer(b[n+o:n+o+l],'<u2');s=0
  for m,k in zip(x['muscles'],h['counts'][1:]):
    v=votes.setdefault(m['name'],[np.zeros(F),0]);v[0][f[s:s+k//3]]+=1;v[1]+=1 if k else 0;s+=k//3
N=[k for k in votes if k!='Neck'];S=np.array([votes[k][0]/votes[k][1] for k in N]);
# where two muscles overlap, the one lying on top (or the smaller one) keeps the spot
top=['Lats','Traps','Rear Delts','Side Delts','Front Delts','Glutes','Abductors','Hamstrings','Adductors','Biceps','Triceps','Calves','Tibialis','Quads','Core','Chest','Lower Back','Upper Back','Obliques','Forearms','Hip Flexors']
rank=np.array([top.index(k) for k in N]);best=np.where(S>0,rank[:,None],99).argmin(0);lab=np.where(S.max(0)>0.0,best,-1)
print('overlap',((S>0).sum(0)>1).sum(),'unlabelled',(lab<0).sum())
IDS=['chest_up','chest_mid','chest_low','traps','front_delt','side_delt','rear_delt','biceps','triceps','forearms','abs_up','abs_low','obliques','lats','mid_back','lower_back','glutes','glute_med','quads','hip_flex','adductors','hams','calves','tib']
one={'Traps':'traps','Front Delts':'front_delt','Side Delts':'side_delt','Rear Delts':'rear_delt','Biceps':'biceps','Triceps':'triceps','Forearms':'forearms','Obliques':'obliques','Lats':'lats','Upper Back':'mid_back','Lower Back':'lower_back','Glutes':'glutes','Abductors':'glute_med','Quads':'quads','Hip Flexors':'quads','Adductors':'adductors','Hamstrings':'hams','Calves':'calves','Tibialis':'tib'}
C=R.rest[R.tri].mean(1);reg=np.zeros(F,int)
for i,k in enumerate(N):
  m=lab==i
  if k=='Chest':
    y=C[:,1];x=abs(C[:,0]);lo,hi=np.percentile(y[m],[1,99]);print('chest',lo,hi)
    a=hi-(hi-lo)*.36;b=hi-(hi-lo)*.70
    reg[m&(y>=a)]=1;reg[m&(y<a)&(y>=b)]=2;reg[m&(y<b)]=3
  elif k=='Core':
    y=C[:,1];lo,hi=np.percentile(y[m],[1,99]);print('core',lo,hi);cut=lo+(hi-lo)*.47
    reg[m&(y>=cut)]=11;reg[m&(y<cut)]=12
  else: reg[m]=IDS.index(one[k])+1
# drop specks: a face takes the label of its neighbours when nearly all of them agree
from collections import defaultdict
E=defaultdict(list)
for f,t in enumerate(R.tri):
  for a,b in((0,1),(1,2),(2,0)): E[tuple(sorted((t[a],t[b])))].append(f)
nb=[[] for _ in range(F)]
for v in E.values():
  if len(v)==2: nb[v[0]].append(v[1]);nb[v[1]].append(v[0])
I=np.array([(f,g) for f in range(F) for g in nb[f]]);deg=np.bincount(I[:,0],minlength=F)[:,None]
H=np.eye(25)[reg]
for _ in range(10): q=np.zeros_like(H);np.add.at(q,I[:,0],H[I[:,1]]);H=.4*H+.6*q/np.maximum(deg,1)
reg=H.argmax(1)
np.savez('map.npz',reg=reg,rest=R.rest,tri=R.tri)
print({i:int((reg==k+1).sum()) for k,i in enumerate(IDS)})
json.dump(IDS,open('mapids.json','w'))
# drawn mesh with uv from the rig file
b=open(D+'rigs/body-palm-flat-male.bin','rb').read();n=0;L=json.load(open(D+'rigs/body-palm-flat-male.json'))['layout'];print(L)
g=lambda k,t:np.frombuffer(b[n+L[k][0]:n+L[k][0]+L[k][1]],t)
weld=g('weld','<u2');idx=g('indices','<u2');uv=g('uv' if 'uv' in L else 'uvs','<u2');print(len(weld),len(idx),len(uv),uv.max())
P=np.round(R.rest*16000).astype('<i2')
o=struct.pack('<4I',len(R.rest),len(weld),len(idx),16000)+P.tobytes()+weld.tobytes()+idx.tobytes()+uv.astype('<u2').tobytes()+reg.astype('u1').tobytes()
open('body.bin','wb').write(o);print(len(o)/1e3,'KB');assert (weld[idx].reshape(-1,3)==R.tri).all()
