import sys
import numpy as np
from collections import defaultdict,Counter
from autochess_tools.bots import styles as S, assist as A
from autochess_tools.bots.report import load,base
ab=S.Ablation(); S.SAMPLE=10**6; S.PANEL=60; tm=lambda r:'混合' if r['time'][1] else r['time'][0]
for run in sys.argv[1:]:
    R=load(run); T=[r for r in R if r['t']=='turn' and r['lineup'] and ab.known(r['lineup'])]; rank={(r['seed'],r['swap'],r['seat']):r['rank'] for r in R if r['t']=='end'}
    for lab in('6–10','11–15','16 起'):
        s=S.classify([r for r in T if r['turn'] in S.STAGES[lab]],ab,np.random.default_rng(3)); w=defaultdict(list); g=defaultdict(list); n=len(s); c=Counter(tm(r) for r in s); h=[{base(x) for u in r['lineup'] for x in u if x} for r in s]
        for a,b,p in A.fights(s,S.STAGES[lab]):
            if not .9<a['value']/max(b['value'],1)<1.1: continue
            for x,y,z in((a,b,p),(b,a,1-p)):
                if tm(x)!=tm(y): w[tm(x)].append(z)
                if x['gain'][0]!=y['gain'][0]: g[x['gain'][0]].append(z)
        print(run,lab,'时机 占/实战胜',' '.join(f"{t}{c[t]/n:.0%}/{np.mean(w[t]):.0%}({len(w[t])})" for t in('战前','入场','交战','混合')),'| 收益 实战胜',' '.join(f"{k}{np.mean(v):.0%}" for k,v in sorted(g.items(),key=lambda kv:-len(kv[1]))[:6]),'| 虎王{:.0%} 玄凤{:.0%} 两张{:.0%}'.format(*(np.mean([q<=x for x in h]) for q in({'tiger_king'},{'phoenix'},{'tiger_king','phoenix'}))))
