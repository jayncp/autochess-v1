import json,copy
import numpy as np
from collections import defaultdict
from pathlib import Path
from autochess_tools.bots import styles as S, assist as AS
from autochess_tools.bots.report import load,base,CARDS
from autochess_tools.data import name,REPO
from autochess_engine import Engine
RAW,AW=(json.loads((REPO/f'data/{f}.json').read_text()) for f in('cards','awakened')); ab=S.Ablation(); S.PANEL=60; tm=lambda r:'混合' if r['time'][1] else r['time'][0]; has=lambda r:{base(c) for u in r['lineup'] for c in u if c}
C4=('white_wolf_king','nine_tailed_fox','panda_hero','king_cobra','snow_yak','griffin_knight')
V={'white_wolf_king':[(0,0),(3,0),(5,0),(0,2),(3,2)],'nine_tailed_fox':[(0,0),(3,0),(5,0),(0,3),(3,3)],'panda_hero':[(0,0),(3,0),(5,0),(0,2),(3,2)]}
extra=[]
for c,vs in V.items():
    for p,r in vs[1:]:
        for d in RAW:
            if d['id']==c: n=copy.deepcopy(d); n['id']=f'{c}~{p}_{r}'; n['strength']+=p; n['skills_1']['rage']+=r; extra.append(n)
E=Engine(str(REPO/'data/cards.json'),json.dumps(AW+extra)); ix={c:i for i,c in enumerate(E.ids())}
def enc(L):
    X=np.full((len(L),7,2),-1,np.int32)
    for i,l in enumerate(L):
        for k,(u,q) in enumerate(l): X[i,k]=ix[u],ix.get(q or '',-1)
    return X
peers=[c for c,v in CARDS.items() if v['type']=='character' and v['star']==4]
for lab,(a,b) in {'7–10':(7,10),'11–13':(11,13),'16起':(16,99)}.items():
    T=[dict(r,seed=r['seed']+10**7*i) for i,run in enumerate(('gS','gSr','gS2')) for r in load(run) if r['t']=='turn' and r['lineup'] and a<=r['turn']<=b and ab.known(r['lineup'])]; S.SAMPLE=10**6; s=S.classify(T,ab,np.random.default_rng(2)); en=[r for r in s if tm(r)=='交战']; w=defaultdict(lambda:[[],[]])
    for x0,y0,p in AS.fights(s,range(a,b+1)):
        if .9<x0['value']/max(y0['value'],1)<1.1:
            for x,y,z in((x0,y0,p),(y0,x0,1-p)):
                if tm(x)=='交战' and tm(y)!='交战': h=has(x); [w[c][c in h].append(z) for c in C4]
    print('##',lab,'交战阵容里 出场、有它/没它',' '.join(f"{name(c)}{sum(c in has(r) for r in en)/len(en):.0%} {np.mean(w[c][1]) if len(w[c][1])>25 else float('nan'):.0%}/{np.mean(w[c][0]):.0%}" for c in C4),'| 全体出场',' '.join(f"{name(c)}{sum(c in has(r) for r in s)/len(s):.0%}" for c in C4))
    g=np.random.default_rng(3); foe=enc([s[i]['lineup'] for i in g.choice(len(s),200,replace=False)])
    for who,P in(('交战阵容',en),('所有阵容',s)):
        sp=[(r['lineup'],i) for r in P for i,u in enumerate(r['lineup']) if u[0] in peers]; sp=[sp[i] for i in g.choice(len(sp),min(140,len(sp)),replace=False)]; val={}
        for c in peers+[x['id'] for x in extra]:
            Y=[];cut=[0]
            for l,i in sp:
                for j in range(len(l)): n=[list(u) for u in l]; u=n.pop(i); u[0]=c; Y.append([*n[:j],u,*n[j:]])
                cut.append(len(Y))
            v=np.asarray(E.cross(enc(Y),foe)).mean(1); val[c]=np.mean([v[q:z].max() for q,z in zip(cut,cut[1:])])
        med=np.median([val[c] for c in peers]); rk=lambda x:1+sum(val[c]>x for c in peers)
        print('  换进',who,' ; '.join(f"{name(c)} "+' '.join(f"{'现在' if (p,r)==(0,0) else ('力+%d'%p if p else '')+('狂暴+%d'%r if r else '')}:第{rk(val[c if (p,r)==(0,0) else f'{c}~{p}_{r}'])}({val[c if (p,r)==(0,0) else f'{c}~{p}_{r}']-med:+.1%})" for p,r in vs) for c,vs in V.items()),f"| 眼镜王蛇第{rk(val['king_cobra'])} 雪域神牛第{rk(val['snow_yak'])} 狮鹫第{rk(val['griffin_knight'])} 共{len(peers)}",flush=True)
