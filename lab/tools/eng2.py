import sys,json
import numpy as np
from collections import defaultdict,Counter
from autochess_tools.bots import styles as S, assist as A
from autochess_tools.bots.report import load,base,CARDS
from autochess_tools.data import name,REPO
from autochess_engine import Engine
ab=S.Ablation(); S.SAMPLE=10**6; S.PANEL=60; CL={'petrifying_eye','medusa'}
T=[r for run in('nS2tok','nS2r') for r in load(run) if r['t']=='turn' and r['lineup'] and ab.known(r['lineup'])]
tm=lambda r:'混合' if r['time'][1] else r['time'][0]; has=lambda r:len(CL&{base(c) for u in r['lineup'] for c in u if c})
def clearless(n):
    a,b=(json.loads((REPO/f'data/{f}.json').read_text()) for f in('cards','awakened'))
    for c in a+b:
        sp=c.get('special_skills') or {}
        if 'clear_skills' in sp:
            k=sp['clear_skills']['count']-(2-n)
            if n: sp['clear_skills']['count']=k
            else: c['special_skills']='clear' if c['type']=='equipment' else {}; 
            if not c['special_skills']: del c['special_skills']
    p=f'/tmp/bot-lab/cl{n}.json'; open(p,'w').write(json.dumps(a)); return Engine(p,json.dumps(b))
E1,E0=clearless(1),clearless(0)
def enc(E,L):
    ix={c:i for i,c in enumerate(E.ids())}; X=np.full((len(L),7,2),-1,np.int32)
    for i,l in enumerate(L):
        for k,(u,e) in enumerate(l): X[i,k]=ix[u],ix.get(e or '',-1)
    return X
for lab in('11–15','16 起'):
    s=S.classify([r for r in T if r['turn'] in S.STAGES[lab]],ab,np.random.default_rng(3)); w=defaultdict(list); q=defaultdict(list)
    for a,b,p in A.fights(s,S.STAGES[lab]):
        if not .9<a['value']/max(b['value'],1)<1.1: continue
        for x,y,z in((a,b,p),(b,a,1-p)):
            if tm(x)!=tm(y): w[tm(x)].append(z); q[tm(x),min(has(y),1)].append(z)
    print('##',lab,'平均价值',' '.join(f"{t}{np.mean([r['value'] for r in s if tm(r)==t]):.0f}" for t in('战前','入场','交战','混合')),'| 实战，价值相近',' '.join(f"{t}{np.mean(w[t]):.0%}({len(w[t])})" for t in('战前','入场','交战','混合')))
    print('   对面没有/有清除技能',' '.join(f"{t}{np.mean(q[t,0]):.0%}/{np.mean(q[t,1]):.0%}" for t in('战前','入场','交战','混合')))
    rng=np.random.default_rng(5); foe=[s[i]['lineup'] for i in rng.choice(len(s),250,replace=False)]
    for t in('战前','入场','交战','混合'):
        g=[r for r in s if tm(r)==t]; me=[g[i]['lineup'] for i in rng.choice(len(g),min(250,len(g)),replace=False)]
        print(f"   {t} 对全部：清两位{np.asarray(ab.engine.cross(ab.encode(me),ab.encode(foe))).mean():.0%} 清一位{np.asarray(E1.cross(enc(E1,me),enc(E1,foe))).mean():.0%} 不清{np.asarray(E0.cross(enc(E0,me),enc(E0,foe))).mean():.0%} 自己带清除的{np.mean([has(r)>0 for r in g]):.0%} 常用",'、'.join(f"{name(c)}{v/len(g):.0%}" for c,v in Counter(c for r in g for c in {base(c) for u in r['lineup'] for c in u if c}).most_common(7)))
    print('   交战阵容主要收益',' '.join(f"{k}{v:.0%}" for k,v in [(k,v/sum(1 for r in s if tm(r)=='交战')) for k,v in Counter(r['gain'][0] for r in s if tm(r)=='交战').most_common(5)]))
