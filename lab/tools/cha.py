import json,copy
import numpy as np
from autochess_tools.bots import styles as S
from autochess_tools.bots.report import load,base,CARDS
from autochess_tools.data import REPO
from autochess_engine import Engine
RAW,AW=(json.loads((REPO/f'data/{f}.json').read_text()) for f in('cards','awakened')); ab=S.Ablation(); src={c['id']:c for c in RAW+AW}; X=[]
def mk(i,p=0,ins=None,g=None):
    n=copy.deepcopy(src[i]); n['id']=f'z{len(X)}'; n['strength']+=p
    if ins: n['skills_1']['inspire']=ins
    if g: n['special_skills']['grant']['amount']=g
    X.append(n); return n['id']
W=[('现在',"chanter"),('给1',mk('chanter',g=1)),('给1 力+3',mk('chanter',3,g=1)),('给1 力+6',mk('chanter',6,g=1)),('给1 振奋3',mk('chanter',ins=3,g=1)),('觉醒现在(给4)','chanter_awakened'),('觉醒给3',mk('chanter_awakened',g=3)),('觉醒给2',mk('chanter_awakened',g=2))]
E=Engine(str(REPO/'data/cards.json'),json.dumps(AW+X)); ix={c:i for i,c in enumerate(E.ids())}
def enc(L):
    Z=np.full((len(L),7,2),-1,np.int32)
    for i,l in enumerate(L):
        for k,(u,q) in enumerate(l): Z[i,k]=ix[u],ix.get(q or '',-1)
    return Z
peers=[c for c,v in CARDS.items() if v['type']=='character' and v['star']==4]
for lab,(a,b) in {'8–10':(8,10),'11–15':(11,15),'16起':(16,99)}.items():
    T=[r for run in('hS','hSr','hS2') for r in load(run) if r['t']=='turn' and r['lineup'] and a<=r['turn']<=b and ab.known(r['lineup'])]; q=np.random.default_rng(3); foe=enc([T[i]['lineup'] for i in q.choice(len(T),200,replace=False)]); n=np.mean([any(base(u)=='chanter' for u,_ in r['lineup']) for r in T])
    for who,Z in(('所有阵容',T),('有骑士王或圣杯的',[r for r in T if any(base(u)=='knight_king' or (e and base(e)=='holy_grail') for u,e in r['lineup'])])):
        sp=[(Z[i]['lineup'],k) for i in q.choice(len(Z),min(len(Z),2500),replace=False) for k,u in enumerate(Z[i]['lineup']) if u[0] in peers]; sp=[sp[i] for i in q.choice(len(sp),min(150,len(sp)),replace=False)]; val={}
        for c in peers+[x for _,x in W]:
            if c in val: continue
            Y=[];cut=[0]
            for l,i in sp:
                for j in range(len(l)): m=[list(u) for u in l]; u=m.pop(i); u[0]=c; Y.append([*m[:j],u,*m[j:]])
                cut.append(len(Y))
            v=np.asarray(E.cross(enc(Y),foe)).mean(1); val[c]=np.mean([v[m:z].max() for m,z in zip(cut,cut[1:])])
        med=np.median([val[c] for c in peers]); print(lab,who,f"圣咏者出场{n:.0%}",' '.join(f"{t}:第{1+sum(val[p]>val[c] for p in peers)}({val[c]-med:+.1%})" for t,c in W),flush=True)
