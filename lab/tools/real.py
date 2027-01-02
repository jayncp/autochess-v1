import sys
import numpy as np
from collections import defaultdict,Counter
from autochess_tools.bots import styles as S, assist as A
from autochess_tools.bots.report import load
ab=S.Ablation(); S.SAMPLE=10**6; S.PANEL=70
for run in sys.argv[1:]:
    R=load(run); T=[r for r in R if r['t']=='turn' and r['lineup'] and ab.known(r['lineup'])]; rank={(r['seed'],r['swap'],r['seat']):r['rank'] for r in R if r['t']=='end'}
    for lab in('11–15','16 起'):
        s=S.classify([r for r in T if r['turn'] in S.STAGES[lab]],ab,np.random.default_rng(3)); n=len(s); w=defaultdict(list); W=defaultdict(list); tm=defaultdict(list)
        for a,b,p in A.fights(s,S.STAGES[lab]):
            for x,y,z in((a,b,p),(b,a,1-p)):
                if x['gain'][0]!=y['gain'][0] and .9<x['value']/max(y['value'],1)<1.1: w[x['gain'][0]].append(z)
                if x['gain'][0]=='腐蚀' and y['gain'][0]!='腐蚀': W[y['gain'][0]].append(z)
                t=lambda r:'混合' if r['time'][1] else r['time'][0]
                if t(x)!=t(y): tm[t(x)].append(z)
        L={}
        for r in s: k=(r['seed'],r['swap'],r['seat']); L[k]=r if k not in L or L[k]['turn']<r['turn'] else L[k]
        F=Counter(r['gain'][0] for k,r in L.items() if rank.get(k)==1); f=sum(F.values())
        print(run,lab,'实战胜率（价值相近，对别的收益）',' '.join(f"{g}{np.mean(v):.0%}({len(v)})" for g,v in sorted(w.items(),key=lambda kv:-len(kv[1]))[:7]),'| 腐蚀实战打',' '.join(f"{g}{np.mean(v):.0%}({len(v)})" for g,v in W.items() if len(v)>=25),'| 时机',' '.join(f"{g}{np.mean(v):.0%}" for g,v in tm.items() if len(v)>50),'| 第一名' if lab=='16 起' else '',' '.join(f"{g}{v/f:.0%}" for g,v in F.most_common(5)) if lab=='16 起' else '')
