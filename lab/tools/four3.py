import json,copy
import numpy as np
from autochess_tools.bots import styles as S
from autochess_tools.bots.report import load,base,CARDS
from autochess_tools.data import name,REPO
from autochess_engine import Engine
RAW,AW=(json.loads((REPO/f'data/{f}.json').read_text()) for f in('cards','awakened')); ab=S.Ablation(); S.PANEL=60; tm=lambda r:'混合' if r['time'][1] else r['time'][0]
def g(c): return next(x for x in RAW+AW if x['id']==c)
VV={}
def add(tag,src,p=0,r=0,gr=None):
    n=copy.deepcopy(g(src)); n['id']=f'x{len(VV)}'; n['strength']+=p; n['skills_1']['rage']=r or n['skills_1']['rage']
    if gr: n['special_skills']['grant']['amount']=gr
    VV[n['id']]=(tag,n); return n['id']
W='white_wolf_king'; Q='panda_hero'
P=[('熊猫现在',Q),('熊猫狂12',add('',Q,r=12)),('白狼现在',W),('成长4',add('',W,gr=4)),('成长5',add('',W,gr=5)),('狂10',add('',W,r=10)),('狂12',add('',W,r=12)),('狂14',add('',W,r=14)),('力20',add('',W,p=4)),('力24',add('',W,p=8)),('力20狂10',add('',W,p=4,r=10)),('力20狂12',add('',W,p=4,r=12)),('力22狂12',add('',W,p=6,r=12))]
QA,WA=Q+'_awakened',W+'_awakened'
PA=[('熊猫*现狂16',QA),('熊猫*狂12',add('',QA,r=12)),('熊猫*狂18',add('',QA,r=18)),('熊猫*狂24',add('',QA,r=24)),('白狼*现',WA),('白狼*成长8',add('',WA,gr=8)),('白狼*狂24',add('',WA,r=24)),('白狼*力20狂20',add('',WA,p=4,r=20)),('白狼*力20狂24',add('',WA,p=4,r=24)),('白狼*力30狂18成长3',add('',WA,p=14,r=18,gr=3))]
E=Engine(str(REPO/'data/cards.json'),json.dumps(AW+[v[1] for v in VV.values()])); ix={c:i for i,c in enumerate(E.ids())}
def enc(L):
    X=np.full((len(L),7,2),-1,np.int32)
    for i,l in enumerate(L):
        for k,(u,q) in enumerate(l): X[i,k]=ix[u],ix.get(q or '',-1)
    return X
peers=[c for c,v in CARDS.items() if v['type']=='character' and v['star']==4]; res={}
for lab,(a,b) in {'7–10':(7,10),'11–13':(11,13),'16起':(16,99)}.items():
    T=[r for run in('gS','gSr','gS2') for r in load(run) if r['t']=='turn' and r['lineup'] and a<=r['turn']<=b and ab.known(r['lineup'])]; S.SAMPLE=9000; s=S.classify(T,ab,np.random.default_rng(2)); en=[r for r in s if tm(r)=='交战']; q=np.random.default_rng(3); foe=enc([s[i]['lineup'] for i in q.choice(len(s),200,replace=False)])
    combo=[r for r in en if any(base(u)=='tiger_king' for u,_ in r['lineup'])]
    full=[r for r in combo if any(base(u)=='phoenix' for u,_ in r['lineup'])]
    for who,Z in(('交战',en),('有虎王',combo),('虎王+玄凤',full)):
        sp=[(r['lineup'],i) for r in Z for i,u in enumerate(r['lineup']) if u[0] in peers]
        if len(sp)<60: print(lab,who,'太少',len(sp)); continue
        sp=[sp[i] for i in q.choice(len(sp),min(130,len(sp)),replace=False)]; val={}
        for c in peers+[x for _,x in P+PA]:
            if c in val: continue
            Y=[];cut=[0]
            for l,i in sp:
                for j in range(len(l)): n=[list(u) for u in l]; u=n.pop(i); u[0]=c; Y.append([*n[:j],u,*n[j:]])
                cut.append(len(Y))
            v=np.asarray(E.cross(enc(Y),foe)).mean(1); val[c]=np.mean([v[m:z].max() for m,z in zip(cut,cut[1:])])
        med=np.median([val[c] for c in peers]); o=sorted((val[c] for c in peers),reverse=True)
        print(f"## {lab} {who}（第1名{o[0]-med:+.1%}）",'；'.join(f"{t} 第{1+sum(x>val[c] for x in o)}({val[c]-med:+.1%})" for t,c in P),'| 觉醒',' '.join(f"{t}{val[c]-med:+.1%}" for t,c in PA),flush=True)
