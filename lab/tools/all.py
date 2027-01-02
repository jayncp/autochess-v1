import sys
import numpy as np
from collections import defaultdict,Counter
from autochess_tools.bots import styles as S, assist as A
from autochess_tools.bots.report import load,base,CARDS
from autochess_tools.data import name
ab=S.Ablation(); S.SAMPLE=10**6; S.PANEL=60; tm=lambda r:'混合' if r['time'][1] else r['time'][0]; TT=('战前','入场','交战','混合'); runs=sys.argv[1:]
R=[dict(r,seed=r['seed']+10**7*i) for i,run in enumerate(runs) for r in load(run)]; T=[r for r in R if r['t']=='turn' and r['lineup'] and ab.known(r['lineup'])]; rank={(r['seed'],r['swap'],r['seat']):r['rank'] for r in R if r['t']=='end'}; key=lambda r:(r['seed'],r['swap'],r['seat']); maj={}
print('###',runs)
for lab in S.STAGES:
    s=S.classify([r for r in T if r['turn'] in S.STAGES[lab]],ab,np.random.default_rng(3)); n=len(s); w=defaultdict(list); m=defaultdict(list)
    for a,b,p in A.fights(s,S.STAGES[lab]):
        if not .9<a['value']/max(b['value'],1)<1.1: continue
        for x,y,z in((a,b,p),(b,a,1-p)):
            if tm(x)!=tm(y): w[tm(x)].append(z); m[tm(x),tm(y)].append(z)
            if x['style']!=y['style']: w['S',x['style']].append(z)
    last={}
    for r in s: k=key(r); last[k]=r if k not in last or last[k]['turn']<r['turn'] else last[k]
    maj[lab]={k:tm(r) for k,r in last.items()}; gn=defaultdict(Counter); [gn[k].update([r['gain'][0]]) for k,r in last.items()]; maj[lab+'g']={k:r['gain'][0] for k,r in last.items()}
    print('==',lab,n)
    for t in TT:
        g=[r for r in s if tm(r)==t]; f=[k for k,r in last.items() if tm(r)==t]; C=Counter(c for r in g for c in {base(x) for u in r['lineup'] for x in u if x}); O=Counter(c for r in s if tm(r)!=t for c in {base(x) for u in r['lineup'] for x in u if x}); no=n-len(g)
        v=Counter(r['gain'][0] for r in g).most_common(6); sig=sorted((c for c in C if C[c]/len(g)>=.15),key=lambda c:-(C[c]/len(g)-O[c]/no))[:7]
        print(f"{t} 占{len(g)/n:.0%} 胜{np.mean(w[t]):.0%}({len(w[t])}) 平均名次{np.mean([rank[k] for k in f]):.2f} 第一{np.mean([rank[k]==1 for k in f]):.0%} | 变种",' '.join(f"{q}{c/len(g):.0%}(胜{np.mean(w['S',t+q]) if w['S',t+q] else float('nan'):.0%},{len(w['S',t+q])})" for q,c in v),'| 特征牌','、'.join(f"{name(c)}{C[c]/len(g):.0%}" for c in sig),'| 打',' '.join(f"{u}{np.mean(m[t,u]):.0%}({len(m[t,u])})" for u in TT if m[t,u]))
for a,b in(('6–10','11–15'),('11–15','16 起')):
    for sfx,ks in(('',TT),('g',('集结','振奋','腐蚀','清除','防守','协战','狂暴'))):
        J=defaultdict(Counter)
        for k,v in maj[b+sfx].items():
            if k in maj[a+sfx]: J[maj[a+sfx][k]][v]+=1
        print(f"过渡 {a}→{b}",' ; '.join(f"{q}({sum(J[q].values())})→"+' '.join(f"{z}{c/sum(J[q].values()):.0%}" for z,c in J[q].most_common(4)) for q in ks if sum(J[q].values())>=40))
